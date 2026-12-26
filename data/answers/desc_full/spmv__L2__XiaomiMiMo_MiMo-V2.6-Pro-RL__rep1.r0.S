/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * Computes y = M*x, where the nrows x ncols matrix M is stored in CSR
 * format (rowptr has nrows+1 entries, nonzeros of row i live at
 * rowptr[i] .. rowptr[i+1]-1 in col/val).
 *
 * System V AMD64 ABI entry values:
 *   rdi = nrows    rsi = ncols (unused)
 *   rdx = rowptr   rcx = col   r8 = val
 *   r9  = x        8(%rsp) = y
 *
 * Register allocation while running:
 *   rbx  = nrows          r12 = rowptr base
 *   r13  = col base       r14 = val base
 *   r15  = x base         r8  = y base
 *   rdi  = row index i    rsi = k (index into col/val)
 *   rdx  = row end index
 *   r11  = vector loop limit
 *   rax,rcx,r9,r10 = scratch
 *   ymm0 = 4-lane accumulator, xmm6 = scalar tail accumulator
 *
 * Inner loop builds a 4-lane vector of gathered x values (scalar loads,
 * then a cheap merge), multiplies by the packed val quad and adds it to
 * a 4-lane accumulator.  Tail elements are done with scalar SSE2 loads.
 * Only AVX (256-bit FP / VEX.128) is used, no AVX2, no AVX-512.
 */

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        mov     %r8, %r14               /* r14 = val                    */
        mov     8(%rsp), %r8            /* r8  = y (stack argument)     */

        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %rbx              /* nrows                        */
        mov     %rdx, %r12              /* rowptr                       */
        mov     %rcx, %r13              /* col                          */
        mov     %r9,  %r15              /* x                            */

        xor     %rdi, %rdi              /* i = 0                        */

/* ---------------------------------- rows -------------------------------- */
.Lrow:
        cmp     %rbx, %rdi
        jge     .Ldone

        mov     (%r12,%rdi,8), %rsi     /* k   = rowptr[i]              */
        mov     8(%r12,%rdi,8), %rdx    /* end = rowptr[i+1]            */

        vxorpd  %ymm0, %ymm0, %ymm0    /* vector accumulator (4 lanes) */
        vxorpd  %xmm6, %xmm6, %xmm6    /* scalar tail accumulator      */

        mov     %rdx, %rax              /* remaining = end - k          */
        sub     %rsi, %rax
        cmp     $4, %rax
        jl      .Lscalar                /* fewer than 4 nonzeros        */
        and     $3, %rax                /* number of tail nonzeros      */
        mov     %rdx, %r11
        sub     %rax, %r11              /* vlimit = end - tail          */

        .p2align 4
/* --------------------- vector loop: 4 nonzeros per pass ------------------ */
.Lvloop:
        /* column indices of the next 4 nonzeros */
        mov     (%r13,%rsi,8), %rax
        mov     8(%r13,%rsi,8), %rcx
        mov     16(%r13,%rsi,8), %r9
        mov     24(%r13,%rsi,8), %r10

        /* gather 4 doubles from x */
        vmovsd  (%r15,%rax,8), %xmm1
        vmovsd  (%r15,%rcx,8), %xmm2
        vmovsd  (%r15,%r9,8),  %xmm3
        vmovsd  (%r15,%r10,8), %xmm5

        vunpcklpd %xmm2, %xmm1, %xmm1    /* [x0, x1]                   */
        vunpcklpd %xmm5, %xmm3, %xmm3    /* [x2, x3]                   */
        vinsertf128 $1, %xmm3, %ymm1, %ymm1 /* [x0, x1, x2, x3]        */

        vmovupd (%r14,%rsi,8), %ymm2    /* val[k .. k+3]               */
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0

        add     $4, %rsi
        cmp     %r11, %rsi
        jne     .Lvloop

/* ----------------- scalar tail: 0..3 remaining nonzeros ------------------ */
.Lscalar:
        cmp     %rdx, %rsi
        jge     .Lstore
.Lsloop:
        mov     (%r13,%rsi,8), %rax
        vmovsd  (%r15,%rax,8), %xmm1
        vmulsd  (%r14,%rsi,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm6, %xmm6
        inc     %rsi
        cmp     %rdx, %rsi
        jl      .Lsloop

/* ---------------------------- reduce and store --------------------------- */
.Lstore:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm6, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%rdi,8)      /* y[i] = sum                  */
        inc     %rdi
        jmp     .Lrow

/* ---------------------------------- exit --------------------------------- */
.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   spmv, .-spmv

        .section        .note.GNU-stack,"",@progbits
