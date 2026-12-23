.section .rodata
.align 32
one_third:
    .double 0.333333333333333333333333333333333333
    .double 0.333333333333333333333333333333333333
    .double 0.333333333333333333333333333333333333
    .double 0.333333333333333333333333333333333333

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Load constant 1/3 into ymm3 (broadcast to all 4 lanes)
    vbroadcastsd one_third(%rip), %ymm3

    # tsteps in %rdi, n in %rsi, A in %rdx, B in %rcx
    test %rdi, %rdi
    jz .Ldone

.Louter:
    # ---------------------------------------------------------
    # First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # src = A (%rdx), dst = B (%rcx)
    # ---------------------------------------------------------
    mov %rsi, %r8          # %r8 = n
    sub $2, %r8            # %r8 = n-2
    mov %r8, %r9
    and $3, %r9            # %r9 = remainder = (n-2) % 4
    shr $2, %r8            # %r8 = vector_count = (n-2) / 4
    mov $8, %rax           # byte offset for i=1 (1*8=8)
    test %r8, %r8
    jz .Lrem1
.Lvec1:
    vmovupd -8(%rdx, %rax), %ymm0   # A[i-1 .. i+2]
    vmovupd (%rdx, %rax), %ymm1     # A[i .. i+3]
    vmovupd 8(%rdx, %rax), %ymm2    # A[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx, %rax)     # store to B[i .. i+3]
    add $32, %rax
    dec %r8
    jnz .Lvec1

.Lrem1:
    test %r9, %r9
    jz .Lend1
.Lrem_loop1:
    vmovsd -8(%rdx, %rax), %xmm0
    vmovsd (%rdx, %rax), %xmm1
    vmovsd 8(%rdx, %rax), %xmm2
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx, %rax)
    add $8, %rax
    dec %r9
    jnz .Lrem_loop1
.Lend1:

    # ---------------------------------------------------------
    # Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    # src = B (%rcx), dst = A (%rdx)
    # ---------------------------------------------------------
    mov %rsi, %r8
    sub $2, %r8
    mov %r8, %r9
    and $3, %r9
    shr $2, %r8
    mov $8, %rax           # byte offset for i=1
    test %r8, %r8
    jz .Lrem2
.Lvec2:
    vmovupd -8(%rcx, %rax), %ymm0
    vmovupd (%rcx, %rax), %ymm1
    vmovupd 8(%rcx, %rax), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx, %rax)
    add $32, %rax
    dec %r8
    jnz .Lvec2

.Lrem2:
    test %r9, %r9
    jz .Lend2
.Lrem_loop2:
    vmovsd -8(%rcx, %rax), %xmm0
    vmovsd (%rcx, %rax), %xmm1
    vmovsd 8(%rcx, %rax), %xmm2
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx, %rax)
    add $8, %rax
    dec %r9
    jnz .Lrem_loop2
.Lend2:

    # Next time step
    dec %rdi
    jnz .Louter

.Ldone:
    ret
.size jacobi1d, .-jacobi1d
