    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# Arguments:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   stack: 8(%rbp) = r

bicg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp               # align stack

    mov %rdi, %r13             # m
    mov %rsi, %r14             # n
    mov %rdx, %r15             # A
    mov %rcx, %rbx             # s
    mov %r8,  %r12             # q
    mov %r9,  %rcx             # p
    mov 16(%rbp), %r11         # r

    # --- Initialize s to 0.0 ---
    xor %eax, %eax
    vxorpd %ymm0, %ymm0, %ymm0
.Linit_s_loop:
    cmp %r13, %rax
    jge .Linit_s_done
    vmovupd %ymm0, (%rbx,%rax,8)
    add $4, %rax
    jmp .Linit_s_loop
.Linit_s_done:
    # Handle remainder for s (if m not multiple of 4)
    mov %r13, %rcx
    and $3, %rcx
    cmp $0, %rcx
    je .Linit_s_complete
    vxorpd %xmm1, %xmm1, %xmm1
    xor %eax, %eax
.Linit_s_rem:
    cmp %rcx, %rax
    jge .Linit_s_complete
    movsd %xmm1, (%rbx,%rax,8)
    inc %rax
    jmp .Linit_s_rem
.Linit_s_complete:

    # --- Main loop over i = 0 .. n-1 ---
    xor %r10, %r10             # i = 0
.Louter:
    cmp %r14, %r10
    jge .Ldone

    # q[i] = 0.0
    vxorpd %xmm2, %xmm2, %xmm2
    vmovsd %xmm2, (%r12,%r10,8)

    # Load r[i]
    movsd (%r11,%r10,8), %xmm3

    # A row pointer = A + i*m
    mov %r10, %rax
    imul %r13, %rax
    lea (%r15,%rax,8), %rsi   # A_row

    # vector dot products and updates
    xor %r8d, %r8d            # j = 0 (as vector index)
    vxorpd %ymm4, %ymm4, %ymm4   # sum_q = 0.0 (vector accumulator)

.Linner:
    mov %r8d, %eax
    shl $2, %eax              # j*4
    cmp %r13, %rax            # if (j*4 >= m) exit
    jge .Linner_done

    # Load A[i][j..j+3]
    vmovupd (%rsi,%rax,8), %ymm5

    # Load p[j..j+3]
    vmovupd (%rcx,%rax,8), %ymm6

    # q[i] += A * p  (vector)
    vfmadd231pd %ymm5, %ymm6, %ymm4

    # s[j..j+3] += r[i] * A[j..j+3]
    vbroadcastsd %xmm3, %ymm7
    vmovupd (%rbx,%rax,8), %ymm8
    vfmadd231pd %ymm7, %ymm5, %ymm8
    vmovupd %ymm8, (%rbx,%rax,8)

    add $4, %r8d
    jmp .Linner

.Linner_done:
    # Reduce q sum and store
    vextractf128 $1, %ymm4, %xmm5
    vaddpd %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmovsd %xmm4, (%r12,%r10,8)

    # Handle remainder (j from j_last to m-1) scalar
    mov %r8d, %eax
    shl $2, %eax
    cmp %r13, %rax
    jge .Lnext_i

.Lremainder:
    # load A[i][j]
    movsd (%rsi,%rax,8), %xmm5
    # load p[j]
    movsd (%rcx,%rax,8), %xmm6
    # q[i] += A*p
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    vmovsd %xmm4, (%r12,%r10,8)  # store partial q

    # s[j] += r[i] * A[j]
    movsd (%rsi,%rax,8), %xmm5   # reload A[j]
    mulsd %xmm3, %xmm5
    movsd (%rbx,%rax,8), %xmm6   # load s[j]
    addsd %xmm5, %xmm6
    movsd %xmm6, (%rbx,%rax,8)

    inc %rax
    cmp %r13, %rax
    jl .Lremainder

.Lnext_i:
    inc %r10
    jmp .Louter

.Ldone:
    vzeroupper
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size bicg, .-bicg
