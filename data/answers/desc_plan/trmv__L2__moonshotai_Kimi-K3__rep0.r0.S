/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 *   y = L x, where L is an n x n lower-triangular matrix (row-major).
 *   Only entries (i, j) with j <= i are read.
 *
 * System V calling convention:
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *
 * Uses AVX (4 doubles/iteration) when the CPU supports it (checked with
 * CPUID + XGETBV), otherwise an SSE2 path (2 doubles/iteration).
 */
        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        /* rbx is clobbered by CPUID; stash x and y in r8/r9 (also
         * clobbered inputs for CPUID: rdx and rcx). */
        push    %rbx
        mov     %rdx, %r8
        mov     %rcx, %r9

        /* CPUID leaf 1: require OSXSAVE (ecx bit 27) and AVX (ecx bit 28). */
        mov     $1, %eax
        xor     %ecx, %ecx
        cpuid
        mov     %ecx, %eax
        and     $0x18000000, %eax
        cmp     $0x18000000, %eax
        jne     .Lsse_entry

        /* XGETBV: XCR0 must have XMM (bit 1) and YMM (bit 2) enabled. */
        xor     %ecx, %ecx
        xgetbv                          /* result in edx:eax */
        and     $6, %eax
        cmp     $6, %eax
        jne     .Lsse_entry

        /* ----------------------- AVX path ----------------------- */
        mov     %r8, %rdx               /* restore x */
        mov     %r9, %rcx               /* restore y */
        pop     %rbx

        /* rdi = rows remaining, rsi = current L row base,
         * rdx = x base (fixed),   rcx = current y element,
         * r10 = row stride (8n),  r11 = current row length (i+1). */
        mov     %rdi, %r10
        shl     $3, %r10                /* r10 = n * 8 bytes */
        xor     %r11d, %r11d            /* row length starts at 0 */

.Lavx_row:
        inc     %r11                    /* row length = i + 1 */
        mov     %r11, %rax              /* rax = elements left in dot product */
        mov     %rsi, %r8               /* r8 = running L row pointer */
        mov     %rdx, %r9               /* r9 = running x pointer */
        vxorpd  %ymm0, %ymm0, %ymm0     /* vector accumulator */
        vxorpd  %xmm2, %xmm2, %xmm2     /* scalar remainder accumulator */

        cmp     $4, %rax
        jb      .Lavx_tail
.Lavx_vec:                              /* 4 doubles per iteration */
        vmovupd (%r8), %ymm1
        vmulpd  (%r9), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $32, %r8
        add     $32, %r9
        sub     $4, %rax
        cmp     $4, %rax
        jae     .Lavx_vec

.Lavx_tail:                             /* 0..3 leftover doubles */
        test    %rax, %rax
        jz      .Lavx_reduce
.Lavx_scalar:
        vmovsd  (%r8), %xmm1
        vmulsd  (%r9), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm2, %xmm2
        add     $8, %r8
        add     $8, %r9
        dec     %rax
        jnz     .Lavx_scalar

.Lavx_reduce:                           /* horizontal sum of ymm0 + xmm2 */
        vextractf128 $1, %ymm0, %xmm3
        vaddpd  %xmm3, %xmm0, %xmm0     /* [a0+a2, a1+a3] */
        vunpckhpd %xmm0, %xmm0, %xmm3   /* xmm3 low = a1+a3 */
        vaddsd  %xmm3, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)           /* y[i] = result */

        add     %r10, %rsi              /* advance to next L row */
        add     $8, %rcx                /* advance to next y element */
        dec     %rdi
        jnz     .Lavx_row

        vzeroupper
        ret

        /* ----------------------- SSE2 path ---------------------- */
.Lsse_entry:
        mov     %r8, %rdx               /* restore x */
        mov     %r9, %rcx               /* restore y */
        pop     %rbx

        mov     %rdi, %r10
        shl     $3, %r10                /* r10 = n * 8 bytes */
        xor     %r11d, %r11d

.Lsse_row:
        inc     %r11                    /* row length = i + 1 */
        mov     %r11, %rax              /* elements left in dot product */
        mov     %rsi, %r8
        mov     %rdx, %r9
        xorpd   %xmm0, %xmm0            /* vector accumulator */
        xorpd   %xmm2, %xmm2            /* scalar remainder accumulator */

        cmp     $2, %rax
        jb      .Lsse_tail
.Lsse_vec:                              /* 2 doubles per iteration */
        movupd  (%r8), %xmm1
        mulpd   (%r9), %xmm1
        addpd   %xmm1, %xmm0
        add     $16, %r8
        add     $16, %r9
        sub     $2, %rax
        cmp     $2, %rax
        jae     .Lsse_vec

.Lsse_tail:                             /* 0 or 1 leftover double */
        test    %rax, %rax
        jz      .Lsse_reduce
        movsd   (%r8), %xmm1
        mulsd   (%r9), %xmm1
        addsd   %xmm1, %xmm2

.Lsse_reduce:                           /* horizontal sum of xmm0 + xmm2 */
        movapd  %xmm0, %xmm3
        unpckhpd %xmm3, %xmm3           /* xmm3 low = high double of xmm0 */
        addsd   %xmm3, %xmm0
        addsd   %xmm2, %xmm0
        movsd   %xmm0, (%rcx)           /* y[i] = result */

        add     %r10, %rsi              /* advance to next L row */
        add     $8, %rcx                /* advance to next y element */
        dec     %rdi
        jnz     .Lsse_row
        ret
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
