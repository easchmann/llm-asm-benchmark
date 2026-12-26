# atax: y = A^T (A x)
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# A is m x n row-major: A[i*n + j]. x,y length n, tmp length m (scratch).
# System V AMD64: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp

    .text
    .globl atax
    .p2align 4
    .type atax, @function
atax:
    push %rbx
    push %r13
    push %r14
    push %r15

    mov %rdi, %r15          # r15 = m (saved counter source)
    mov %rdx, %r13          # r13 = A base pointer
    mov %r9, %r14           # r14 = tmp base pointer
    mov %r8, %rbx           # rbx = y base pointer
                            # rsi = n (kept), rcx = x (kept)

    ########################################################################
    # Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]   (row dot products)
    # rdx walks A row by row contiguously (A is dense row-major)
    ########################################################################
    mov %r13, %rdx          # rdx = A walk pointer
    mov %r15, %r10          # r10 = i counter
.Lp1_row:
    vxorpd %ymm0, %ymm0, %ymm0      # vector accumulators (4 lanes each)
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %xmm6, %xmm6, %xmm6      # scalar accumulator for tail
    mov %rcx, %r11                  # r11 = x walk pointer (reset each row)
    mov %rsi, %rax                  # rax = j counter = n

.Lp1_vec16:                         # 16 doubles per iteration
    cmp $16, %rax
    jl .Lp1_vec4
    vmovupd (%rdx), %ymm4
    vmovupd (%r11), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    vmovupd 32(%rdx), %ymm4
    vmovupd 32(%r11), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1
    vmovupd 64(%rdx), %ymm4
    vmovupd 64(%r11), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    vmovupd 96(%rdx), %ymm4
    vmovupd 96(%r11), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    add $128, %rdx
    add $128, %r11
    sub $16, %rax
    jmp .Lp1_vec16

.Lp1_vec4:                          # remaining full 4-double blocks
    cmp $4, %rax
    jl .Lp1_tail
    vmovupd (%rdx), %ymm4
    vmovupd (%r11), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    add $32, %rdx
    add $32, %r11
    sub $4, %rax
    jmp .Lp1_vec4

.Lp1_tail:                          # scalar remainder (1..3 elements)
    test %rax, %rax
    je .Lp1_reduce
.Lp1_tail_loop:
    vmovsd (%rdx), %xmm4
    vmulsd (%r11), %xmm4, %xmm4
    vaddsd %xmm4, %xmm6, %xmm6
    add $8, %rdx
    add $8, %r11
    dec %rax
    jne .Lp1_tail_loop

.Lp1_reduce:                        # horizontal reduce of ymm0..ymm3 + tail
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # lane0 = total sum
    vaddsd %xmm6, %xmm0, %xmm0
    vmovsd %xmm0, (%r9)             # tmp[i] = result
    add $8, %r9
    dec %r10
    jne .Lp1_row

    ########################################################################
    # Phase 2: y = A^T tmp
    # Zero y, then y[:] += tmp[i] * A[i, :] for each row i (axpy form,
    # row-major friendly).
    ########################################################################
    vxorpd %ymm3, %ymm3, %ymm3      # zero vector
    mov %rsi, %rax
    mov %rbx, %r8                   # r8 = y walk pointer
.Lzero_vec:
    cmp $4, %rax
    jl .Lzero_tail
    vmovups %ymm3, (%r8)
    add $32, %r8
    sub $4, %rax
    jmp .Lzero_vec
.Lzero_tail:
    test %rax, %rax
    je .Lzero_done
.Lzero_tail_loop:
    vmovsd %xmm3, (%r8)
    add $8, %r8
    dec %rax
    jne .Lzero_tail_loop
.Lzero_done:

    mov %r13, %rdx                  # rdx = A walk pointer (restart)
    mov %r14, %r9                   # r9 = tmp walk pointer
    mov %r15, %r10                  # r10 = i counter
.Lp2_row:
    vbroadcastsd (%r9), %ymm7       # t = tmp[i]
    add $8, %r9
    mov %rbx, %r8                   # restart y at y[0]
    mov %rsi, %rax                  # rax = j counter = n

.Lp2_vec16:                         # 16 doubles per iteration
    cmp $16, %rax
    jl .Lp2_vec4
    vmovupd (%rdx), %ymm1
    vmulpd %ymm7, %ymm1, %ymm1
    vmovupd (%r8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8)
    vmovupd 32(%rdx), %ymm1
    vmulpd %ymm7, %ymm1, %ymm1
    vmovupd 32(%r8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, 32(%r8)
    vmovupd 64(%rdx), %ymm1
    vmulpd %ymm7, %ymm1, %ymm1
    vmovupd 64(%r8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, 64(%r8)
    vmovupd 96(%rdx), %ymm1
    vmulpd %ymm7, %ymm1, %ymm1
    vmovupd 96(%r8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, 96(%r8)
    add $128, %rdx
    add $128, %r8
    sub $16, %rax
    jmp .Lp2_vec16

.Lp2_vec4:                          # remaining full 4-double blocks
    cmp $4, %rax
    jl .Lp2_tail
    vmovupd (%rdx), %ymm1
    vmulpd %ymm7, %ymm1, %ymm1
    vmovupd (%r8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8)
    add $32, %rdx
    add $32, %r8
    sub $4, %rax
    jmp .Lp2_vec4

.Lp2_tail:                          # scalar remainder (1..3 elements)
    test %rax, %rax
    je .Lp2_next
.Lp2_tail_loop:
    vmovsd (%rdx), %xmm1
    vmulsd %xmm7, %xmm1, %xmm1
    vaddsd (%r8), %xmm1, %xmm1
    vmovsd %xmm1, (%r8)
    add $8, %rdx
    add $8, %r8
    dec %rax
    jne .Lp2_tail_loop

.Lp2_next:
    dec %r10
    jne .Lp2_row

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %rbx
    ret
    .size atax, .-atax
