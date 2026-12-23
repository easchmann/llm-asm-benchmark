.text
.globl bicg
.type bicg,@function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [stack] = r

bicg:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    # save args
    mov %rdi, %r10      # m
    mov %rsi, %r11      # n
    mov %rdx, %r12      # A
    mov %rcx, %r13      # s
    mov %r8,  %r14      # q
    mov %r9,  %r15      # p
    mov 56(%rsp), %rbp  # r  (return addr + 6 pushes = 8*7=56)

    # zero s[0..m-1]
    xor %rax, %rax
    mov %r10, %rcx
    shr $2, %rcx         # m/4
    vxorpd %ymm0, %ymm0, %ymm0
.zero_s_vec:
    test %rcx, %rcx
    jz .zero_s_tail_setup
    vmovupd %ymm0, (%r13, %rax, 8)
    add $4, %rax
    dec %rcx
    jmp .zero_s_vec
.zero_s_tail_setup:
    mov %r10, %rcx
.zero_s_tail:
    cmp %rax, %rcx
    jle .zero_s_done
    movq $0, (%r13, %rax, 8)
    inc %rax
    jmp .zero_s_tail
.zero_s_done:

    # main loop over rows i = 0..n-1
    xor %r9, %r9          # i = 0
.row_loop:
    cmp %r9, %r11
    jle .done

    # row pointer: A + i*m
    mov %r9, %rax
    imul %r10, %rax
    lea (%r12, %rax, 8), %rbx   # rbx = row pointer

    # r_i scalar, broadcast
    vbroadcastsd (%rbp, %r9, 8), %ymm1   # ymm1 = r[i]

    # q accumulator for dot product with p
    vxorpd %ymm2, %ymm2, %ymm2    # vector accumulator
    vxorpd %xmm3, %xmm3, %xmm3    # scalar accumulator (low)

    xor %rcx, %rcx    # j = 0
    mov %r10, %rdx
    shr $2, %rdx      # m/4 iterations
    mov %rdx, %r8     # counter

.col_vec_loop:
    test %r8, %r8
    jz .col_tail_setup

    # s[j..j+3] += A[i,j..j+3] * r[i]
    vmovupd (%rbx, %rcx, 8), %ymm4        # A row chunk
    vmovupd (%r13, %rcx, 8), %ymm5        # current s chunk
    vfmadd231pd %ymm1, %ymm4, %ymm5       # ymm5 = ymm4*ymm1 + ymm5
    vmovupd %ymm5, (%r13, %rcx, 8)

    # q[i] accumulate A[i,j..j+3] * p[j..j+3]
    vmovupd (%r15, %rcx, 8), %ymm6        # p chunk
    vfmadd231pd %ymm4, %ymm6, %ymm2       # ymm2 += ymm4*ymm6

    add $4, %rcx
    dec %r8
    jmp .col_vec_loop

.col_tail_setup:
    # horizontal sum ymm2 into scalar
    vextractf128 $1, %ymm2, %xmm7
    vaddpd %xmm7, %xmm2, %xmm7       # xmm7 = low128 + high128
    vhaddpd %xmm7, %xmm7, %xmm7      # sum of 2 doubles
    vmovsd %xmm7, %xmm3, %xmm3       # add into scalar acc (xmm3 currently 0)
    # fix: xmm3 should accumulate; since xmm3 was 0, just move
    vaddsd %xmm7, %xmm3, %xmm3

.col_tail:
    cmp %rcx, %r10
    jle .col_done
    vmovsd (%rbx, %rcx, 8), %xmm4     # A[i,j]
    vmovsd (%r15, %rcx, 8), %xmm6     # p[j]
    vmulsd %xmm4, %xmm6, %xmm8
    vaddsd %xmm8, %xmm3, %xmm3        # accumulate into q sum

    vmovsd (%r13, %rcx, 8), %xmm5     # s[j]
    vmulsd %xmm4, %xmm1, %xmm9        # A[i,j]*r[i]   (xmm1 low lane holds r[i])
    vaddsd %xmm9, %xmm5, %xmm5
    vmovsd %xmm5, (%r13, %rcx, 8)

    inc %rcx
    jmp .col_tail

.col_done:
    vmovsd %xmm3, (%r14, %r9, 8)     # q[i] = sum

    inc %r9
    jmp .row_loop

.done:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size bicg, .-bicg
