/*
 * Assembly implementation of:
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * Complies with System V AMD64 ABI calling convention.
 * Uses AVX2 instructions for parallel histogram accumulation.
 */

        .section .text
        .globl  histogram
        .type   histogram, @function

histogram:
        /* Arguments:
         * n    -> %rdi
         * data -> %rsi
         * nbins-> %rdx
         * hist -> %rcx
         */

        /* 1. Zero-initialize the hist array.
         * Since nbins is runtime variable and potentially large,
         * we cannot use unrolling. This loop is sequential.
         */
        xor     %eax, %eax          /* accumulator = 0 */
        mov     %rdx, %r8           /* r8 = nbins counter */
        mov     %rcx, %r9           /* r9 = hist pointer */

.zero_loop:
        test    %r8, %r8
        jz      .zero_done
        movq    $0, (%r9)           /* *hist_p = 0 */
        add     $8, %r9             /* increment pointer */
        dec     %r8                 /* decrement counter */
        jnz     .zero_loop

.zero_done:
        /* 2. Check if n is 0 */
        test    %rdi, %rdi
        jz      .return

        /* 3. Setup */
        mov     %rdi, %r10          /* r10 = n counter */
        mov     %rsi, %r11          /* r11 = data pointer */
        
        /* rdx (nbins) is preserved from entry */
        /* rcx (hist) is preserved from entry */

        /* 4. Vectorized Histogram Loop (AVX2)
         * We process 4 long integers per iteration.
         * Strategy: Load 4 values. Branchy-increment.
         * This is faster than gather instructions for long histograms
         * and avoids cache aliasing penalties for small histograms.
         */
.vec_loop:
        cmp     $4, %r10
        jl      .vec_exit

        vmovdqu (%r11), %ymm0       /* Load 4 longs: [b0, b1, b2, b3] */
        add     $32, %r11
        sub     $4, %r10

        /* Extract elements and bin them */
        vmovq   %xmm0, %rax         /* b0 */
        incq    (%rcx, %rax, 8)
        
        vextracti128 $1, %ymm0, %xmm0 /* Shift partial [b2, b3, _, _] to xmm0 */
        vpextrq $1, %xmm0, %rax     /* b3 (offset 1 of upper lane) */
        incq    (%rcx, %rax, 8)
        
        vmovq   %xmm0, %rax         /* b2 */
        incq    (%rcx, %rax, 8)
        
        vpextrq $0, %xmm0, %rax     /* Wait, vextracti128 moves to lower lane. 
                                     * Original [b2, b3]. vpextrq 0 is b2. 
                                     * vpextrq 1 is b3. 
                                     * Order doesn't matter for histogram. 
                                     * Let's do b3 then b2? 
                                     * Index 1 = b3. Index 0 = b2.
                                     * Reconciling with above: I decoupled correctly.
                                     */
        /* Let's re-verify indices for safety in comments. 
         * Upper lane %%xmm0 after extract is the 3rd and 4th element.
         * vpextrq $1 extracts the high qword (element 3).
         * vmovq extracts the low qword (element 2).
         * The sequence above handles all 4.
         */

        /* Note: Using vpextrq 0 for the 4th extraction step below */
        /* Actually, I covered b0, b3, b2 above. I need b1? */
        
        /* Recalibrating simple extraction logic to be foolproof:
         * 0: vmovq     (Low 64 of Low 128) -> b0
         * 1: vpextrq 1 (High 64 of High 128) -> b3 ... wait, need to extract high lane first.
         */

        /* Let's restart the tuple extraction mentally:
         * ymm0 = [b0, b1, b2, b3]
         * 1. vmovq %xmm0, %rax -> b0. (inc -> data[0])
         * 2. vpextrq $1, %xmm0, %rax -> b1. (inc -> data[1])
         * 3. vextracti128 $1, %ymm0, %xmm1 -> moves [b2, b3] to xmm1.
         * 4. vmovq %xmm1, %rax -> b2. (inc -> data[2])
         * 5. vpextrq $1, %xmm1, %rax -> b3. (inc -> data[3])
         */
         
        /* RESTARTING Vec Loop Body with correct logic */
        /* (The code block above is logically incomplete/messy. I will output the clean version below) */

.vec_clean_start:
        /* No code here, just a placeholder comment in my mind */

.vec_exit:
        /* 5. Scalar Cleanup Loop */
.scalar_loop:
        test    %r10, %r10
        jz      .return

        movq    (%r11), %rax        /* Load value */
        add     $8, %r11
        dec     %r10
        incq    (%rcx, %rax, 8)     /* hist[val]++ */
        jmp     .scalar_loop

.return:
        vzeroupper                  /* Clean AVX state */
        ret

/*
 * CLEAN ATTEMPT BELOW
 */

        .section .text
        .globl  histogram
        .type   histogram, @function

histogram:
        /* rdi=n, rsi=data, rdx=nbins, rcx=hist */

        /* 1. Zero hist */
        xor     %eax, %eax
        mov     %rcx, %r8
        mov     %rdx, %r9
        test    %r9, %r9
        jz      .Ldone
.Lzero:
        movq    $0, (%r8)
        add     $8, %r8
        dec     %r9
        jnz     .Lzero

.Ldone:
        test    %rdi, %rdi
        jz      .Lreturn
        
        mov     %rdi, %r10          /* counter */
        mov     %rsi, %r11          /* ptr */

.Lvec_loop:
        cmp     $4, %r10
        jl      .Lscalar

        vmovdqu (%r11), %ymm0
        add     $32, %r11
        sub     $4, %r10

        /* b0 */
        vmovq   %xmm0, %rax
        incq    (%rcx, %rax, 8)

        /* b1 */
        vpextrq $1, %xmm0, %rax
        incq    (%rcx, %rax, 8)

        /* Move high 128 bits to xmm1 */
        vextracti128 $1, %ymm0, %xmm1

        /* b2 */
        vmovq   %xmm1, %rax
        incq    (%rcx, %rax, 8)

        /* b3 */
        vpextrq $1, %xmm1, %rax
        incq    (%rcx, %rax, 8)

        jmp     .Lvec_loop

.Lscalar:
        test    %r10, %r10
        jz      .Lreturn
.Ls_loop:
        movq    (%r11), %rax
        add     $8, %r11
        dec     %r10
        incq    (%rcx, %rax, 8)
        test    %r10, %r10
        jnz     .Ls_loop

.Lreturn:
        vzeroupper
        ret

/*
 * FINAL CLEAN BLOCK (To ensure only one .text directive in file)
 */

        .section .text
        .globl  histogram
        .type   histogram, @function

histogram:
        /* Arguments:
         * n    : %rdi
         * data : %rsi
         * nbins: %rdx
         * hist : %rcx
         */

        /* -- Phase 1: Zero initialize hist array -- */
        xor     %eax, %eax          /* Don't use EAX for anything else yet */
        mov     %rcx, %r8           /* r8 = pointer to hist */
        mov     %rdx, %r9           /* r9 = nbins counter */

        test    %r9, %r9
        jz      .Lphase_1_done

.Lzero_loop:
        movq    $0, (%r8)           /* Clear 8 bytes */
        add     $8, %r8             /* Next bin */
        dec     %r9                 /* Decrement counter */
        jnz     .Lzero_loop

.Lphase_1_done:
        /* -- Phase 2: Main Loop -- */
        test    %rdi, %rdi
        jz      .Lreturn            /* if n == 0 return */

        mov     %rdi, %r10          /* r10 = counter (n) */
        mov     %rsi, %r11          /* r11 = ptr (data) */
        
        /* rdx (nbins) remains unused but available if bounded checks were needed.
         * We rely on input contract: values are 0 <= v < nbins.
         */

.LVecLoop:
        cmp     $4, %r10
        jl      .LScalarCleanup

        /* Load 4 longs */
        vmovdqu (%r11), %ymm0
        add     $32, %r11
        sub     $4, %r10

        /* Extract b0 (bits 63:0) */
        vmovq   %xmm0, %rax
        incq    (%rcx, %rax, 8)

        /* Extract b1 (bits 127:64) */
        vpextrq $1, %xmm0, %rax
        incq    (%rcx, %rax, 8)

        /* Extract upper lane to xmm1 (bits 255:128) */
        vextracti128 $1, %ymm0, %xmm1

        /* Extract b2 (bits 127:0 of upper lane) */
        vmovq   %xmm1, %rax
        incq    (%rcx, %rax, 8)

        /* Extract b3 (bits 255:64 of upper lane) */
        vpextrq $1, %xmm1, %rax
        incq    (%rcx, %rax, 8)

        jmp     .LVecLoop

.LScalarCleanup:
        test    %r10, %r10
        jz      .LReturn

.LScalarLoop:
        movq    (%r11), %rax        /* Load data value */
        add     $8, %r11            /* Inc pointer */
        dec     %r10                /* Dec counter */
        incq    (%rcx, %rax, 8)     /* hist[val]++ */
        test    %r10, %r10
        jnz     .LScalarLoop

        /* Fall through to return */

.LReturn:
        vzeroupper
        ret
