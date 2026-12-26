.globl jacobi2d
.text

.align 16
jacobi2d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12        # tsteps
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A
    movq %rcx, %r15        # B

    # rbx = n * 8 (row stride in bytes)
    movq %r13, %rax
    shlq $3, %rax
    movq %rax, %rbx

    # rbp = n - 2 (number of interior rows/cols)
    movq %r13, %rbp
    subq $2, %rbp

    # r10 = (n-2) / 4
    movq %rbp, %rax
    shrq $2, %rax
    movq %rax, %r10

    # Load 0.2 constant (4x) into YMM0
    vmovupd .Lconst_02(%rip), %ymm0

    # Time step loop (countdown)
    movq %r12, %r9
    testq %r9, %r9
    jz .Ldone

.Ltstep:
    # ============ Pass 1: src = A (r14), dst = B (r15) ============
    movq %r14, %rax
    addq %rbx, %rax            # rax = &A[n + 0] (row 1 base)
    movq %r15, %rcx
    addq %rbx, %rcx            # rcx = &B[n + 0] (row 1 base)
    movq %rbp, %rsi            # row countdown = n-2

.Lrow1:
    leaq 8(%rax), %rdi         # rdi = &src[i*n + 1]
    leaq 8(%rcx), %rdx         # rdx = &dst[i*n + 1]
    movq %r10, %r8             # SIMD group counter

    testq %r8, %r8
    jz .Lskip_simd1

.Lsimd1:
    movq %rdi, %r11            # r11 = rdi (scratch)
    subq %rbx, %r11            # r11 = &src[(i-1)*n + 1]
    vmovupd (%r11),         %ymm1   # src[i-1][j..j+3]
    vmovupd -8(%rdi),       %ymm2   # src[i][j-1..j+2]
    vmovupd (%rdi),         %ymm3   # src[i][j..j+3]
    vmovupd 8(%rdi),        %ymm4   # src[i][j+1..j+4]
    vmovupd (%rdi,%rbx),    %ymm5   # src[i+1][j..j+3]

    vaddpd %ymm1, %ymm2, %ymm6
    vaddpd %ymm3, %ymm4, %ymm7
    vaddpd %ymm6, %ymm7, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%rdx)

    addq $32, %rdi
    addq $32, %rdx
    decq %r8
    jnz .Lsimd1

.Lskip_simd1:
    # Scalar remainder: count = (n-2) % 4
    movq %rbp, %r8
    andq $3, %r8
    testq %r8, %r8
    jz .Lskip_rem1

.Lrem1:
    movq %rdi, %r11
    subq %rbx, %r11
    movsd (%r11),        %xmm1
    movsd -8(%rdi),      %xmm2
    movsd (%rdi),        %xmm3
    movsd 8(%rdi),       %xmm4
    movsd (%rdi,%rbx),   %xmm5

    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    addsd %xmm4, %xmm3
    addsd %xmm5, %xmm3
    mulsd .Lconst_02s(%rip), %xmm3

    movsd %xmm3, (%rdx)

    addq $8, %rdi
    addq $8, %rdx
    decq %r8
    jnz .Lrem1

.Lskip_rem1:
    # Advance row pointers (rax and rcx were preserved)
    addq %rbx, %rax
    addq %rbx, %rcx
    decq %rsi
    jnz .Lrow1

    # ============ Pass 2: src = B (r15), dst = A (r14) ============
    movq %r15, %rax
    addq %rbx, %rax            # rax = &B[n + 0]
    movq %r14, %rcx
    addq %rbx, %rcx            # rcx = &A[n + 0]
    movq %rbp, %rsi            # row countdown = n-2

.Lrow2:
    leaq 8(%rax), %rdi
    leaq 8(%rcx), %rdx
    movq %r10, %r8

    testq %r8, %r8
    jz .Lskip_simd2

.Lsimd2:
    movq %rdi, %r11
    subq %rbx, %r11
    vmovupd (%r11),         %ymm1
    vmovupd -8(%rdi),       %ymm2
    vmovupd (%rdi),         %ymm3
    vmovupd 8(%rdi),        %ymm4
    vmovupd (%rdi,%rbx),    %ymm5

    vaddpd %ymm1, %ymm2, %ymm6
    vaddpd %ymm3, %ymm4, %ymm7
    vaddpd %ymm6, %ymm7, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%rdx)

    addq $32, %rdi
    addq $32, %rdx
    decq %r8
    jnz .Lsimd2

.Lskip_simd2:
    movq %rbp, %r8
    andq $3, %r8
    testq %r8, %r8
    jz .Lskip_rem2

.Lrem2:
    movq %rdi, %r11
    subq %rbx, %r11
    movsd (%r11),        %xmm1
    movsd -8(%rdi),      %xmm2
    movsd (%rdi),        %xmm3
    movsd 8(%rdi),       %xmm4
    movsd (%rdi,%rbx),   %xmm5

    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    addsd %xmm4, %xmm3
    addsd %xmm5, %xmm3
    mulsd .Lconst_02s(%rip), %xmm3

    movsd %xmm3, (%rdx)

    addq $8, %rdi
    addq $8, %rdx
    decq %r8
    jnz .Lrem2

.Lskip_rem2:
    addq %rbx, %rax
    addq %rbx, %rcx
    decq %rsi
    jnz .Lrow2

    # Next timestep
    decq %r9
    jnz .Ltstep

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 16
.Lconst_02:
    .double 0.2, 0.2, 0.2, 0.2
.align 8
.Lconst_02s:
    .double 0.2
