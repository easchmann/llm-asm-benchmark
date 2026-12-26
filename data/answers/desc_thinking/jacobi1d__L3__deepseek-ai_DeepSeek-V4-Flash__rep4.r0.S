/* jacobi1d.S */
.globl jacobi1d
.type jacobi1d, @function

.text

/* Function: jacobi1d(long tsteps, long n, double *A, double *B) */
/* rdi = tsteps, rsi = n, rdx = A, rcx = B */

jacobi1d:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* We will use:
       r8  = A (base)
       r9  = B (base)
       r10 = n-2 (number of interior points)
       r11 = tsteps loop counter
    */
    movq  %rdx, %r8
    movq  %rcx, %r9
    leaq  -2(%rsi), %r10       /* n-2 */

    /* If n <= 3, fallback to scalar handling since vector width may be > interior */
    cmpq  $3, %rsi
    jle   .Lscalar_only

    /* Check if we can use AVX2 (256-bit) */
    /* We'll check CPUID for AVX2 bit (bit 5 of EBX after CPUID.7.0) */
    movl  $0, %eax
    cpuid
    cmpl  $7, %eax
    jb    .Luse_sse2         /* If max leaf < 7, no AVX2 */

    movl  $7, %eax
    xorl  %ecx, %ecx
    cpuid
    testl $0x20, %ebx        /* AVX2 bit */
    jz    .Luse_sse2

    /* Use AVX2 path */
    .Lavx2_path:
        /* Determine vector count: we'll process 4 doubles at a time (32 bytes) */
        movq  %r10, %rax
        shrq  $2, %rax            /* nvec = (n-2)/4 */
        jz    .Luse_sse2          /* if less than 4 interior, use SSE2 */

        leaq  (%r8,%r10,8), %r12  /* end_A = A + (n-2) */
        leaq  (%r9,%r10,8), %r13  /* end_B = B + (n-2) */

        /* Outer loop over tsteps */
        movq  %rdi, %r14
        .Ltstep_avx:
            /* Phase 1: update B from A */
            xorl  %ecx, %ecx
            movq  %r8, %rdx        /* ptr_A = A */
            movq  %r9, %rsi        /* ptr_B = B */
            .Lupd_B_avx:
                /* Load A[i-1], A[i], A[i+1] using unaligned loads */
                vmovupd -8(%rdx), %ymm0   /* A[i-1]..A[i+2] */
                vmovupd 0(%rdx), %ymm1     /* A[i]..A[i+3] */
                vmovupd 8(%rdx), %ymm2     /* A[i+1]..A[i+4] */

                vaddpd  %ymm0, %ymm1, %ymm3
                vaddpd  %ymm2, %ymm3, %ymm3
                vmulpd  .Lone_third(%rip), %ymm3, %ymm3   /* divide by 3 */

                vmovupd %ymm3, 0(%rsi)     /* store to B */

                addq  $32, %rdx
                addq  $32, %rsi
                addq  $4, %rcx
                cmpq  %r10, %rcx
                jl    .Lupd_B_avx

            /* Phase 2: update A from B (using newly computed B) */
            xorl  %ecx, %ecx
            movq  %r9, %rdx        /* ptr_B */
            movq  %r8, %rsi        /* ptr_A */
            .Lupd_A_avx:
                vmovupd -8(%rdx), %ymm0
                vmovupd 0(%rdx), %ymm1
                vmovupd 8(%rdx), %ymm2

                vaddpd  %ymm0, %ymm1, %ymm3
                vaddpd  %ymm2, %ymm3, %ymm3
                vmulpd  .Lone_third(%rip), %ymm3, %ymm3

                vmovupd %ymm3, 0(%rsi)

                addq  $32, %rdx
                addq  $32, %rsi
                addq  $4, %rcx
                cmpq  %r10, %rcx
                jl    .Lupd_A_avx

            /* Handle remainder (if n-2 not divisible by 4) */
            movq  %r10, %rax
            andq  $3, %rax
            jz    .Lnext_tstep_avx

            /* Scalar remainder for B and A */
            movq  %r10, %rcx
            subq  %rax, %rcx        /* rcx = (n-2) - (n-2)%4 */
            leaq  (%r8,%rcx,8), %rdx  /* A + rem_offset */
            leaq  (%r9,%rcx,8), %rsi  /* B + rem_offset */

            /* Update B remainder */
            .LremB_avx:
                movsd  -8(%rdx), %xmm0
                addsd  0(%rdx), %xmm0
                addsd  8(%rdx), %xmm0
                divsd  .Lthree(%rip), %xmm0
                movsd  %xmm0, 0(%rsi)
                incq   %rcx
                addq   $8, %rdx
                addq   $8, %rsi
                cmpq   %r10, %rcx
                jl     .LremB_avx

            /* Update A remainder */
            movq  %r10, %rcx
            subq  %rax, %rcx
            leaq  (%r9,%rcx,8), %rdx
            leaq  (%r8,%rcx,8), %rsi
            .LremA_avx:
                movsd  -8(%rdx), %xmm0
                addsd  0(%rdx), %xmm0
                addsd  8(%rdx), %xmm0
                divsd  .Lthree(%rip), %xmm0
                movsd  %xmm0, 0(%rsi)
                incq   %rcx
                addq   $8, %rdx
                addq   $8, %rsi
                cmpq   %r10, %rcx
                jl     .LremA_avx

            .Lnext_tstep_avx:
                decq   %r14
                jnz    .Ltstep_avx

            jmp .Ldone

    .Luse_sse2:
        /* Use 128-bit SSE2 (2 doubles at a time) */
        movq  %r10, %rax
        shrq  $1, %rax
        jz    .Lscalar_only   /* if less than 2 interior, only scalar */

        /* Outer tsteps loop */
        movq  %rdi, %r14
        .Ltstep_sse:
            /* Update B from A */
            xorl  %ecx, %ecx
            movq  %r8, %rdx
            movq  %r9, %rsi
            .Lupd_B_sse:
                movupd -8(%rdx), %xmm0
                movupd 0(%rdx), %xmm1
                movupd 8(%rdx), %xmm2

                addpd  %xmm0, %xmm1
                addpd  %xmm2, %xmm1
                mulpd  .Lhalf_third(%rip), %xmm1

                movupd %xmm1, 0(%rsi)

                addq  $16, %rdx
                addq  $16, %rsi
                addq  $2, %rcx
                cmpq  %r10, %rcx
                jl    .Lupd_B_sse

            /* Update A from B */
            xorl  %ecx, %ecx
            movq  %r9, %rdx
            movq  %r8, %rsi
            .Lupd_A_sse:
                movupd -8(%rdx), %xmm0
                movupd 0(%rdx), %xmm1
                movupd 8(%rdx), %xmm2

                addpd  %xmm0, %xmm1
                addpd  %xmm2, %xmm1
                mulpd  .Lhalf_third(%rip), %xmm1

                movupd %xmm1, 0(%rsi)

                addq  $16, %rdx
                addq  $16, %rsi
                addq  $2, %rcx
                cmpq  %r10, %rcx
                jl    .Lupd_A_sse

            /* Handle remainder (if odd number of interior) */
            movq  %r10, %rax
            andq  $1, %rax
            jz    .Lnext_tstep_sse

            /* remainder scalar */
            movq  %r10, %rcx
            decq  %rcx
            leaq  (%r8,%rcx,8), %rdx
            leaq  (%r9,%rcx,8), %rsi
            movsd -8(%rdx), %xmm0
            addsd 0(%rdx), %xmm0
            addsd 8(%rdx), %xmm0
            divsd .Lthree(%rip), %xmm0
            movsd %xmm0, 0(%rsi)

            movsd -8(%rsi), %xmm0
            addsd 0(%rsi), %xmm0
            addsd 8(%rsi), %xmm0
            divsd .Lthree(%rip), %xmm0
            movsd %xmm0, 0(%rdx)

            .Lnext_tstep_sse:
                decq %r14
                jnz  .Ltstep_sse

            jmp .Ldone

    .Lscalar_only:
        /* Simple scalar implementation, valid for any n >= 3 */
        movq  %rsi, %r10
        subq  $2, %r10     /* n-2 interior */
        movq  %rdi, %r14

        .Ltstep_scalar:
            /* update B */
            movq  $1, %rcx
            .Lupd_B_scalar:
                movq  %rcx, %rax
                imulq $8, %rax, %rax
                movsd -8(%r8,%rax), %xmm0
                addsd 0(%r8,%rax), %xmm0
                addsd 8(%r8,%rax), %xmm0
                divsd .Lthree(%rip), %xmm0
                movsd %xmm0, 0(%r9,%rax)
                incq  %rcx
                cmpq  %r10, %rcx
                jle   .Lupd_B_scalar

            /* update A from B */
            movq  $1, %rcx
            .Lupd_A_scalar:
                movq  %rcx, %rax
                imulq $8, %rax, %rax
                movsd -8(%r9,%rax), %xmm0
                addsd 0(%r9,%rax), %xmm0
                addsd 8(%r9,%rax), %xmm0
                divsd .Lthree(%rip), %xmm0
                movsd %xmm0, 0(%r8,%rax)
                incq  %rcx
                cmpq  %r10, %rcx
                jle   .Lupd_A_scalar

            decq  %r14
            jnz   .Ltstep_scalar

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
.Lone_third:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
.Lhalf_third:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
.Lthree:
    .double 3.0

.size jacobi1d, .-jacobi1d
