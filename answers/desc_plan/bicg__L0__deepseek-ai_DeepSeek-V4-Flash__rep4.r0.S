.globl bicg
.text

# void bicg(long m, long n,
#           const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r

bicg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments into callee-saved regs
    movq %rdi, %rbx          # rbx = m
    movq %rsi, %rbp          # rbp = n
    movq %rdx, %r12          # r12 = A
    movq %rcx, %r13          # r13 = s
    movq %r8,  %r14          # r14 = q
    movq %r9,  %r15          # r15 = p
    movq 56(%rsp), %r10      # r10 = r  (entry rsp => return addr; after 6 pushes, r is at 8+48=56)

    # ---- Zero s[0..m-1] ----
    xorl %eax, %eax          # j = 0
    movq %rbx, %rcx          # rcx = m
    movq %r13, %rdx          # rdx = s pointer

    # Vector zero (4 doubles)
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rcx, %r11
    shrq $2, %r11            # count_vectors = m/4
    testq %r11, %r11
    jz   .Lzero_tail

.Lzero_vec:
    vmovupd %ymm0, (%rdx,%rax,8)
    addq $4, %rax
    decq %r11
    jnz .Lzero_vec

.Lzero_tail:
    # scalar tail
    movq %rcx, %r11
    andq $3, %r11            # remaining = m % 4
    testq %r11, %r11
    jz   .Lzero_done

.Lzero_tail_loop:
    movsd %xmm0, (%rdx,%rax,8)   # store 0.0
    incq %rax
    decq %r11
    jnz .Lzero_tail_loop

.Lzero_done:

    # ---- Main outer loop over i ----
    xorl %r11d, %r11d        # i = 0
    movq %rbp, %rax          # n loop counter
    testq %rax, %rax
    jz   .Ldone_outer

.Louter_loop:
    movq %r11, %rdx           # rdx = i
    imulq %rbx, %rdx          # rdx = i*m
    leaq (%r12,%rdx,8), %rsi  # rsi = row_ptr = A + i*m*8

    # Load r_i
    movsd (%r10,%r11,8), %xmm2
    vbroadcastsd %xmm2, %ymm0 # ymm0 = r_i broadcast

    # q[i] = 0.0
    vxorpd %xmm1, %xmm1, %xmm1
    movsd %xmm1, (%r14,%r11,8)

    # Inner loop over j
    xorl %ecx, %ecx           # j = 0
    movq %rbx, %rdi           # rdi = m
    movq %rdi, %r8
    shrq $2, %r8              # count_vectors = m/4
    testq %r8, %r8
    jz   .Linner_tail

    # vector partial sums for q_i
    vxorpd %ymm4, %ymm4, %ymm4  # q_acc = 0

.Linner_vec:
    vmovupd (%rsi,%rcx,8), %ymm1     # A[i*m+j..j+3]
    vmovupd (%r15,%rcx,8), %ymm2     # p[j..j+3]

    # s[j..j+3] += r_i * A_block
    vmulpd %ymm0, %ymm1, %ymm3
    vaddpd (%r13,%rcx,8), %ymm3, %ymm5
    vmovupd %ymm5, (%r13,%rcx,8)

    # q_acc += A_block * p_block
    vfmadd231pd %ymm1, %ymm2, %ymm4

    addq $4, %rcx
    decq %r8
    jnz .Linner_vec

    # reduce q_acc to scalar and add to q[i]
    vextractf128 $1, %ymm4, %xmm5
    vaddpd %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    addsd (%r14,%r11,8), %xmm4
    movsd %xmm4, (%r14,%r11,8)

.Linner_tail:
    # scalar tail (remaining j)
    movq %rbx, %r8
    andq $3, %r8
    testq %r8, %r8
    jz   .Linner_done

.Ltail_loop:
    movsd (%rsi,%rcx,8), %xmm1     # A[i*m+j]
    movsd (%r15,%rcx,8), %xmm2     # p[j]

    # s[j] += r_i * A
    mulsd %xmm0, %xmm1
    addsd (%r13,%rcx,8), %xmm1
    movsd %xmm1, (%r13,%rcx,8)

    # q[i] += A * p
    movsd (%rsi,%rcx,8), %xmm1     # reload A
    mulsd %xmm2, %xmm1
    addsd (%r14,%r11,8), %xmm1
    movsd %xmm1, (%r14,%r11,8)

    incq %rcx
    decq %r8
    jnz .Ltail_loop

.Linner_done:
    incq %r11                    # i++
    decq %rax                    # n loop counter
    jnz .Louter_loop

.Ldone_outer:
    # restore regs and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
