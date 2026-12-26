.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    /* System V AMD64 calling convention:
       rdi = tsteps
       rsi = n
       rdx = A
       rcx = B
    */
    mov     %rdi, %r8           # r8 = tsteps (loop counter)
    test    %r8, %r8
    jz      .Lend               # if tsteps == 0, return (though tsteps >= 1 per spec)

    /* Load constant 1.0/3.0 into ymm15 (broadcast to 4 lanes) */
    vmovsd  .LC1_3(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    mov     %rsi, %r9           # r9 = n
    mov     %r9, %r10
    sub     $2, %r10            # r10 = n - 2

.Louter:
    /* ===== First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ===== */
    /* Vectorized part: process 4 doubles per iteration (i from 1 to n-5) */
    xor     %rax, %rax          # byte index = 0
    add     $8, %rax            # start at i = 1 (byte offset 8)

    mov     %r10, %r11
    sub     $3, %r11            # r11 = n - 5
    shl     $3, %r11            # r11 = (n-5)*8  (vector loop limit)

.Lvec_loop1:
    vmovupd -8(%rdx,%rax), %ymm0    # A[i-1 .. i+2]
    vmovupd (%rdx,%rax), %ymm1      # A[i   .. i+3]
    vmovupd 8(%rdx,%rax), %ymm2     # A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax)      # store to B[i .. i+3]
    add     $32, %rax               # advance by 4 doubles (32 bytes)
    cmp     %r11, %rax
    jle     .Lvec_loop1

    /* Scalar remainder: i from (vector_end) to n-2 */
    mov     %r10, %r11
    shl     $3, %r11                # r11 = (n-2)*8  (scalar loop limit)

.Lscalar_loop1:
    cmp     %r11, %rax
    jg      .Lend_scalar1
    vmovsd  -8(%rdx,%rax), %xmm0
    vaddsd  (%rdx,%rax), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax)
    add     $8, %rax
    jmp     .Lscalar_loop1

.Lend_scalar1:

    /* ===== Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ===== */
    xor     %rax, %rax
    add     $8, %rax

    mov     %r10, %r11
    sub     $3, %r11
    shl     $3, %r11

.Lvec_loop2:
    vmovupd -8(%rcx,%rax), %ymm0
    vmovupd (%rcx,%rax), %ymm1
    vmovupd 8(%rcx,%rax), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax)
    add     $32, %rax
    cmp     %r11, %rax
    jle     .Lvec_loop2

    mov     %r10, %r11
    shl     $3, %r11

.Lscalar_loop2:
    cmp     %r11, %rax
    jg      .Lend_scalar2
    vmovsd  -8(%rcx,%rax), %xmm0
    vaddsd  (%rcx,%rax), %xmm0, %xmm0
    vaddsd  8(%rcx,%rax), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax)
    add     $8, %rax
    jmp     .Lscalar_loop2

.Lend_scalar2:

    /* Next time step */
    dec     %r8
    jnz     .Louter

.Lend:
    ret

.size jacobi1d, .-jacobi1d

.section .rodata
.align 8
.LC1_3:
    .quad 0x3FD5555555555555    # 1.0/3.0 as double
