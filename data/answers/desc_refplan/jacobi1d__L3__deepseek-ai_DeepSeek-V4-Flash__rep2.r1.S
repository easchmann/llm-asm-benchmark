/* jacobi1d: iterative Jacobi 1D stencil, two arrays, alternating updates */
    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */

    /* rdi = 2 * tsteps (number of half-steps) */
    add %rdi, %rdi

    /* r9 = n - 1 (index of last element) */
    lea -1(%rsi), %r9

    /* r8 = 1 + ((n-2) & -4): index where scalar part starts */
    lea -2(%rsi), %rax          /* n-2 */
    and $-4, %rax               /* multiple of 4 */
    lea 1(%rax), %r8            /* add 1 */

    /* ymm2 = 3.0 (broadcast) */
    vbroadcastsd .Lthree(%rip), %ymm2

.Lhalf_step_loop:
    /* while (rdi > 0) */
    test %rdi, %rdi
    jz .Ldone

    /* vector part: i = 1 while i < r8 */
    mov $1, %rax
    cmpq %r8, %rax
    jge .Lscalar_part

.Lvector_loop:
    /* load src[i-1], src[i], src[i+1] */
    vmovupd -8(%rdx,%rax,8), %ymm0     /* src[i-1]..src[i+2] */
    vmovupd (%rdx,%rax,8), %ymm1       /* src[i]..src[i+3]   */
    vaddpd %ymm0, %ymm1, %ymm0
    vmovupd 8(%rdx,%rax,8), %ymm1      /* src[i+1]..src[i+4] */
    vaddpd %ymm1, %ymm0, %ymm0
    vdivpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)

    add $4, %rax
    cmpq %r8, %rax
    jl .Lvector_loop

.Lscalar_part:
    cmpq %r9, %rax
    jge .Lhalf_done

.Lscalar_loop:
    /* dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0 */
    movsd -8(%rdx,%rax,8), %xmm0
    addsd (%rdx,%rax,8), %xmm0
    addsd 8(%rdx,%rax,8), %xmm0
    divsd .Lthree(%rip), %xmm0
    movsd %xmm0, (%rcx,%rax,8)

    inc %rax
    cmpq %r9, %rax
    jl .Lscalar_loop

.Lhalf_done:
    /* swap rdx and rcx */
    xchg %rdx, %rcx

    dec %rdi
    jmp .Lhalf_step_loop

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align 8
.Lthree:
    .double 3.0
    .size jacobi1d, .-jacobi1d
