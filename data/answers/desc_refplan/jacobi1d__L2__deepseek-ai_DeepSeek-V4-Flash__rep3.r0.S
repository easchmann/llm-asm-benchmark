    .text
    .globl jacobi1d
    .type jacobi1d, @function

/* Constants */
    .section .rodata
    .align 32
.LC0:
    .double 3.0, 3.0, 3.0, 3.0

    .text

jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    /* Compute total half-steps = 2 * tsteps */
    lea (,%rdi,2), %rdi          /* rdi = 2*tsteps */

    /* load 3.0 into ymm2 */
    vbroadcastsd .LC0(%rip), %ymm2

    /* Set up loop bounds */
    /* r8 = 1 + ((n - 2) & -4) */
    lea -2(%rsi), %rax           /* n-2 */
    mov %rax, %r9                /* r9 = n-2 */
    and $-4, %rax                /* (n-2) & -4 */
    lea 1(%rax), %r8             /* r8 = 1 + that */
    /* r9 = n-1 */
    lea 1(%r9), %r9              /* r9 = n-1 */

    /* loop over half-steps */
.Lhalf_loop:
    test %rdi, %rdi
    je .Ldone

    /* pointer setup: source = rdx, dest = rcx */
    /* perform vector part for i in [1, r8) step 4 */
    mov $1, %rax                 /* i = 1 */
    cmp %r8, %rax
    jge .Lscalar_begin

.Lvector_loop:
    /* load src[i-1..i+2], src[i..i+3], src[i+1..i+4] */
    vmovupd -8(%rdx,%rax,8), %ymm0   /* src + 8*i - 8 */
    vmovupd (%rdx,%rax,8), %ymm1     /* src + 8*i */
    vaddpd %ymm1, %ymm0, %ymm0       /* sum first two */

    vmovupd 8(%rdx,%rax,8), %ymm1    /* src + 8*i + 8 */
    vaddpd %ymm1, %ymm0, %ymm0       /* sum all three */

    vdivpd %ymm2, %ymm0, %ymm0       /* divide by 3.0 */

    vmovupd %ymm0, (%rcx,%rax,8)     /* store to dst+i */

    add $4, %rax
    cmp %r8, %rax
    jl .Lvector_loop

.Lscalar_begin:
    /* scalar loop for i from max(r8,1) to n-2 */
    mov %r8, %rax                /* i = r8 */
    cmp %r9, %rax
    jge .Lhalf_done

.Lscalar_loop:
    /* loads */
    movsd -8(%rdx,%rax,8), %xmm0   /* src[i-1] */
    addsd (%rdx,%rax,8), %xmm0     /* + src[i] */
    addsd 8(%rdx,%rax,8), %xmm0    /* + src[i+1] */

    divsd %xmm2, %xmm0             /* divide by scalar 3.0 */
    movsd %xmm0, (%rcx,%rax,8)     /* store dst[i] */

    inc %rax
    cmp %r9, %rax
    jl .Lscalar_loop

.Lhalf_done:
    /* swap pointers rdx <-> rcx */
    xchg %rdx, %rcx

    /* decrement half-step counter */
    dec %rdi
    jmp .Lhalf_loop

.Ldone:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
