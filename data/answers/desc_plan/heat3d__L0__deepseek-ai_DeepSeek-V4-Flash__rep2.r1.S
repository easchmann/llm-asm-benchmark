.text
.globl heat3d
# heat3d(tsteps, n, A, B) — rdi, rsi, rdx, rcx

heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # tsteps
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # B

    leaq -1(%r13), %r8       # n-1 (for loops)

    # precompute strides
    movq %r13, %rax
    shlq $3, %rax
    movq %rax, %r11          # n*8 (j stride)

    movq %r13, %rax
    imulq %r13, %rax
    shlq $3, %rax
    movq %rax, %r9           # n*n*8 (i stride)

    movsd .Lc125(%rip), %xmm8
    movsd .Lcminus2(%rip), %xmm9

    xorl %ebp, %ebp          # t = 0

.Ltloop:
    cmpq %r12, %rbp
    jge .Ldone

    # ---- Phase 1: A -> B ----
    movq $1, %rbx
.Li1:
    cmpq %r8, %rbx
    jge .Lphase2

    movq %rbx, %rax
    imulq %r9, %rax          # i * n*n*8
    leaq (%r14,%rax), %rcx   # A + i*n*n*8
    leaq (%r15,%rax), %rdx   # B + i*n*n*8

    movq $1, %r10
.Lj1:
    cmpq %r8, %r10
    jge .Lnext_i1

    movq %r10, %rax
    imulq %r11, %rax         # j * n*8
    leaq (%rcx,%rax), %rsi   # A + (i*n+j)*n*8
    leaq (%rdx,%rax), %rdi   # B + (i*n+j)*n*8

    movq $1, %rcx            # k
.Lk1:
    cmpq %r8, %rcx
    jge .Lnext_j1

    # pointer to A[i][j][k]
    movq %rsi, %rax
    addq %rcx, %rax          # rax = &A[i][j][k] (in bytes, k*8 already? we just add k)

    movq %rsi, %rdx
    addq %rcx, %rdx          # rdx = &A[i][j][k] (same)

    movsd (%rdx), %xmm0      # A[i][j][k]
    movsd -8(%rdx), %xmm1    # A[i][j][k-1]
    movsd 8(%rdx), %xmm2     # A[i][j][k+1]

    # A[i-1][j][k], A[i+1][j][k]
    movq %rdx, %rax
    subq %r9, %rax           # &A[i-1][j][k]
    movsd (%rax), %xmm3
    addq %r9, %rdx
    addq %r9, %rdx           # &A[i+1][j][k]
    movsd (%rdx), %xmm4

    # A[i][j-1][k], A[i][j+1][k]
    movq %rsi, %rax
    addq %rcx, %rax          # &A[i][j][k]
    subq %r11, %rax          # &A[i][j-1][k]
    movsd (%rax), %xmm5
    addq %r11, %rax
    addq %r11, %rax          # &A[i][j+1][k]
    movsd (%rax), %xmm6

    # compute B[i][j][k]
    # 0.125*(xmm3 - 2*xmm0 + xmm4) + 0.125*(xmm5 - 2*xmm0 + xmm6)
    # + 0.125*(xmm1 - 2*xmm0 + xmm2) + xmm0

    # (xmm3 - xmm0) + (xmm4 - xmm0) = xmm3+xmm4-2*xmm0
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7       # 2*xmm0
    movsd %xmm3, %xmm10
    subpd? scalar: use vsubsd from AVX? We'll use simple SSE:
    subsd %xmm7, %xmm3
    addsd %xmm4, %xmm3
    subsd %xmm7, %xmm5
    addsd %xmm6, %xmm5
    subsd %xmm7, %xmm1
    addsd %xmm2, %xmm1
    addsd %xmm5, %xmm3
    addsd %xmm1, %xmm3
    mulsd %xmm8, %xmm3      # 0.125 * sum
    addsd %xmm0, %xmm3      # + center

    # store to B[i][j][k]
    movq %rdi, %rax
    addq %rcx, %rax          # &B[i][j][k]
    movsd %xmm3, (%rax)

    incq %rcx
    jmp .Lk1

.Lnext_j1:
    incq %r10
    jmp .Lj1

.Lnext_i1:
    incq %rbx
    jmp .Li1

.Lphase2:
    # ---- Phase 2: B -> A ----
    movq $1, %rbx
.Li2:
    cmpq %r8, %rbx
    jge .Lnext_t

    movq %rbx, %rax
    imulq %r9, %rax
    leaq (%r14,%rax), %rcx   # A + i*n*n*8
    leaq (%r15,%rax), %rdx   # B + i*n*n*8

    movq $1, %r10
.Lj2:
    cmpq %r8, %r10
    jge .Lnext_i2

    movq %r10, %rax
    imulq %r11, %rax
    leaq (%rcx,%rax), %rsi   # A + (i*n+j)*n*8
    leaq (%rdx,%rax), %rdi   # B + (i*n+j)*n*8

    movq $1, %rcx
.Lk2:
    cmpq %r8, %rcx
    jge .Lnext_j2

    movq %rdi, %rax
    addq %rcx, %rax          # &B[i][j][k]
    movsd (%rax), %xmm0      # B center
    movsd -8(%rax), %xmm1
    movsd 8(%rax), %xmm2

    subq %r9, %rax
    movsd (%rax), %xmm3      # B[i-1]
    addq %r9, %rax
    addq %r9, %rax
    movsd (%rax), %xmm4      # B[i+1]

    movq %rdi, %rax
    addq %rcx, %rax
    subq %r11, %rax
    movsd (%rax), %xmm5      # B[i][j-1]
    addq %r11, %rax
    addq %r11, %rax
    movsd (%rax), %xmm6      # B[i][j+1]

    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    subsd %xmm7, %xmm3
    addsd %xmm4, %xmm3
    subsd %xmm7, %xmm5
    addsd %xmm6, %xmm5
    subsd %xmm7, %xmm1
    addsd %xmm2, %xmm1
    addsd %xmm5, %xmm3
    addsd %xmm1, %xmm3
    mulsd %xmm8, %xmm3
    addsd %xmm0, %xmm3

    movq %rsi, %rax
    addq %rcx, %rax
    movsd %xmm3, (%rax)      # store to A

    incq %rcx
    jmp .Lk2

.Lnext_j2:
    incq %r10
    jmp .Lj2

.Lnext_i2:
    incq %rbx
    jmp .Li2

.Lnext_t:
    incq %rbp
    jmp .Ltloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.Lc125:    .double 0.125
.Lcminus2: .double -2.0
