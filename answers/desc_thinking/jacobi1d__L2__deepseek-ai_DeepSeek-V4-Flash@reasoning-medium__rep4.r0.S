/* jacobi1d.S - x86-64 assembly implementation of 3-point Jacobi stencil */
    .section .rodata
    .p2align 4
ONE_THIRD:
    .double 0.33333333333333333333

    .text
    .globl jacobi1d
    .type jacobi1d, @function

/* Macro to update interior points of dst_ptr from src_ptr */
/* Arguments: src_ptr -> register holding source base pointer */
/*            dst_ptr -> register holding destination base pointer */
/*            prefix  -> unique label prefix */
    .macro UPDATE_STEP src_ptr, dst_ptr, prefix
        test %r15, %r15              /* vector_count == 0 ? */
        jnz \prefix\()_vector_start
        mov $1, %rax                 /* i = 1 */
        jmp \prefix\()_scalar_loop
\prefix\()_vector_start:
        /* vector loop: process 4 interior points per iteration */
        mov %r15, %rcx               /* vector_count */
        shr $2, %rcx                 /* number of 4-element chunks */
        mov $1, %rax                 /* i = 1 */
        vbroadcastsd ONE_THIRD(%rip), %ymm0   /* 1/3 in all lanes */
\prefix\()_vec_loop:
        /* load A[i-1..i+2], A[i..i+3], A[i+1..i+4] */
        mov \src_ptr, %r8            /* source base */
        mov %rax, %r9
        dec %r9                      /* i-1 */
        shl $3, %r9                  /* (i-1)*8 */
        add %r9, %r8                 /* &A[i-1] */
        vmovupd (%r8), %ymm1         /* left */
        lea 8(%r8), %r9              /* &A[i] */
        vmovupd (%r9), %ymm2         /* mid */
        lea 8(%r9), %r10             /* &A[i+1] */
        vmovupd (%r10), %ymm3        /* right */

        vaddpd %ymm2, %ymm1, %ymm1   /* left + mid */
        vaddpd %ymm3, %ymm1, %ymm1   /* + right */
        vmulpd %ymm0, %ymm1, %ymm1   /* * 1/3 */

        /* store to dst[i..i+3] */
        mov \dst_ptr, %r11
        mov %rax, %r9
        shl $3, %r9                  /* i*8 */
        add %r9, %r11                /* &dst[i] */
        vmovupd %ymm1, (%r11)

        add $4, %rax                 /* i += 4 */
        dec %rcx
        jnz \prefix\()_vec_loop

        /* after vector loop, i = vector_count + 1 */
        mov %r15, %rax
        inc %rax
        cmp %r14, %rax
        jg \prefix\()_done           /* if > n_interior, done */
        jmp \prefix\()_scalar_loop

\prefix\()_scalar_loop:
        /* scalar loop: handle remaining 0-3 elements */
        cmp %r14, %rax
        jg \prefix\()_done
        mov \src_ptr, %r8            /* source base */
        mov %rax, %r9
        dec %r9                      /* i-1 */
        movsd (%r8,%r9,8), %xmm1     /* src[i-1] */
        movsd (%r8,%rax,8), %xmm2    /* src[i]   */
        mov %rax, %r9
        inc %r9                      /* i+1 */
        movsd (%r8,%r9,8), %xmm3     /* src[i+1] */
        addsd %xmm2, %xmm1
        addsd %xmm3, %xmm1
        mulsd ONE_THIRD(%rip), %xmm1 /* * 1/3 */

        mov \dst_ptr, %r11
        movsd %xmm1, (%r11,%rax,8)   /* dst[i] = result */
        inc %rax
        jmp \prefix\()_scalar_loop

\prefix\()_done:
    .endm

jacobi1d:
    /* Save callee-saved registers */
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Load arguments */
    mov %rdi, %rbx          /* tsteps */
    mov %rsi, %rbp          /* n */
    mov %rdx, %r12          /* A */
    mov %rcx, %r13          /* B */

    /* Compute n_interior = n - 2 */
    lea -2(%rbp), %r14

    /* vector_count = n_interior & ~3 */
    mov %r14, %r15
    and $-4, %r15           /* multiple of 4 */

.Louter:
    test %rbx, %rbx
    jz .Ldone

    /* B[1..n-2] = (A[i-1]+A[i]+A[i+1])/3 */
    UPDATE_STEP %r12, %r13, B

    /* A[1..n-2] = (B[i-1]+B[i]+B[i+1])/3 */
    UPDATE_STEP %r13, %r12, A

    dec %rbx
    jnz .Louter

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size jacobi1d, .-jacobi1d
