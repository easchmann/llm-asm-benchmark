    .text
    .globl jacobi1d
    .type jacobi1d, @function

/* 
   jacobi1d(tsteps, n, A, B)
   rdi = tsteps, rsi = n, rdx = A, rcx = B
*/

jacobi1d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          /* tsteps */
    movq %rsi, %rbx          /* n */
    movq %rdx, %r13          /* A base */
    movq %rcx, %r14          /* B base */

    /* load 1/3 constant into xmm8 */
    movq $0x3FD5555555555555, %rax
    movq %rax, %xmm8
    vbroadcastsd %xmm8, %ymm8    /* ymm8 = [1/3]*4 */

    /* number of interior elements = n-2 */
    leaq -2(%rbx), %r15          /* r15 = n-2 */

    .Louter:
        testq %r12, %r12
        jz .Ldone

        /* ---- update B from A ---- */

        /* pointer to A[1] */
        leaq 8(%r13), %rdx
        /* pointer to B[1] */
        leaq 8(%r14), %rcx
        /* counter for vector loop */
        movq %r15, %rax          /* rax = n-2 remaining */
        
        /* vector loop while rax >= 4 */
        .Lvector_B:
            cmpq $4, %rax
            jl .Lscalar_B

            vmovupd -8(%rdx), %ymm0    /* A[i-1] */
            vmovupd (%rdx), %ymm1      /* A[i] */
            vmovupd 8(%rdx), %ymm2     /* A[i+1] */
            vaddpd %ymm1, %ymm0, %ymm3
            vaddpd %ymm2, %ymm3, %ymm3
            vmulpd %ymm8, %ymm3, %ymm3
            vmovupd %ymm3, (%rcx)      /* B[i] */

            addq $32, %rdx
            addq $32, %rcx
            subq $4, %rax
            jmp .Lvector_B

        .Lscalar_B:
            testq %rax, %rax
            jz .Lupdate_A

        .Lscalar_B_loop:
            movsd -8(%rdx), %xmm0
            movsd (%rdx), %xmm1
            movsd 8(%rdx), %xmm2
            addsd %xmm1, %xmm0
            addsd %xmm2, %xmm0
            mulsd %xmm8, %xmm0
            movsd %xmm0, (%rcx)

            addq $8, %rdx
            addq $8, %rcx
            decq %rax
            jnz .Lscalar_B_loop

        .Lupdate_A:
            /* ---- update A from B ---- */

            /* pointer to B[1] */
            leaq 8(%r14), %rdx
            /* pointer to A[1] */
            leaq 8(%r13), %rcx
            /* counter */
            movq %r15, %rax

        .Lvector_A:
            cmpq $4, %rax
            jl .Lscalar_A

            vmovupd -8(%rdx), %ymm0    /* B[i-1] */
            vmovupd (%rdx), %ymm1      /* B[i] */
            vmovupd 8(%rdx), %ymm2     /* B[i+1] */
            vaddpd %ymm1, %ymm0, %ymm3
            vaddpd %ymm2, %ymm3, %ymm3
            vmulpd %ymm8, %ymm3, %ymm3
            vmovupd %ymm3, (%rcx)      /* A[i] */

            addq $32, %rdx
            addq $32, %rcx
            subq $4, %rax
            jmp .Lvector_A

        .Lscalar_A:
            testq %rax, %rax
            jz .Lstep_done

        .Lscalar_A_loop:
            movsd -8(%rdx), %xmm0
            movsd (%rdx), %xmm1
            movsd 8(%rdx), %xmm2
            addsd %xmm1, %xmm0
            addsd %xmm2, %xmm0
            mulsd %xmm8, %xmm0
            movsd %xmm0, (%rcx)

            addq $8, %rdx
            addq $8, %rcx
            decq %rax
            jnz .Lscalar_A_loop

        .Lstep_done:
            decq %r12
            jmp .Louter

    .Ldone:
        vzeroupper
        popq %r15
        popq %r14
        popq %r13
        popq %r12
        popq %rbx
        ret
    .size jacobi1d, .-jacobi1d
