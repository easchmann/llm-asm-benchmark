        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        /* Arguments:
           rdi: n
           rsi: sorted
           rdx: q
           rcx: keys
           r8:  idx
        */

        /* Save callee-saved registers */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* avx2_mask: 0xFFFFFFFFFFFFFFFF for matching, 0 otherwise */
        vpcmpeqd %ymm11, %ymm11, %ymm11

        /* Fill ymm12 and ymm13 with n */
        vpbroadcastq %rdi, %ymm12
        vmovdqa  %ymm12, %ymm13

        /* Initialize loop counter t = 0 */
        xorl    %r10d, %r10d

.Lloop_q:
        /* Load key into r11 */
        movq    (%rcx, %r10, 8), %r11

        /* Initialize:
           lo = 0
           hi = n
           cur = 0
        */
        xorq    %r9, %r9               /* lo */
        movq    %rdi, %rbx             /* hi */
        xorq    %r12, %r12             /* cur */

.Lbinary_search:
        cmpq    %rbx, %r9
        jge     .Lno_match

        movq    %rbx, %rax
        subq    %r9, %rax              /* len = hi - lo */
        shrq    $1, %rax               /* step = len >> 1 */
        leaq    (%r9, %rax), %r14      /* pos = lo + step */

        cmpq    $4, %rax
        jb      .Lcheck_scalar

        /* Vectorized search */
        leaq    (%rsi, %r14, 8), %r15  /* addr = sorted + pos * 8 */
        leaq    (%r15, %rax, 8), %r15  /* end_addr = addr + step * 8 */

        vmovdqu (%r15, -32), %ymm0
        vpcmpgtq %ymm0, %ymm13, %ymm0  /* significance: n > val */
        /* Convert 64-bit mask to 8-bit mask and invert:
           since we want val >= key => NOT (key > val) */
        vpcmpgtq %ymm0, %ymm17, %ymm14 /* key > val */
        /* Problem: ymm17 is not initialized. Alternative: broadcast key into ymm17 */
        /* Better: Extract key to ymm17 */
        vmovq    %r11, %xmm17
        vpbroadcastq %xmm17, %ymm17

        vpcmpgtq %ymm17, %ymm0, %ymm14 /* key > val */
        vpxor    %ymm11, %ymm14, %ymm14 /* val >= key */
        vpcmpeqd %ymm15, %ymm15, %ymm15
        vpxor    %ymm15, %ymm15, %ymm15 /* Zero */

        /* Apply significance mask (n > val) */
        vpcmpgtq %ymm0, %ymm13, %ymm15
        vpand    %ymm15, %ymm14, %ymm14

        /* Extract mask */
        vpmovmskb %ymm14, %eax

        /* Vectorized result: base = val + index */
        /* ymm12: base vector (val, val+1, val+2, val+3) */
        vpaddq   %ymm0, %ymm12, %ymm0  /* Actually we want index vector */
        /* Fix: ymm12 should be (0, 1, 2, 3) + val */
        /* Re-eval ymm12: It's currently n. Need separate index vector */
        
        /* Correct Approach: 
           Generate index vector: val+0, val+1, val+2, val+3
           idx_vec = [val, val+1, val+2, val+3]
        */
        vmovdqa  %ymm7, %ymm0          /* Restore ymm7 if used */
        /* Use a dedicated vector for offsets */
        /* NOTE: Keep ymm13, ymm12 as n and sentinel, but we need n+1 logic. */
        /* Let's use ymm12 for result accumulation */
        
        /* Reset ymm12 logic:
           Generate [0, 1, 2, 3] + pos
        */
        vmovdqa  %ymm13, %xmm12        /* Placeholder, actually we need index generation */
        /* Generate index 0..3 */
        vmovdqu  .Lconst_vec(%rip), %ymm12 /* [0, 1, 2, 3] */
        vpaddq   %ymm12, %ymm6, %ymm12  /* ymm6 is pos broadcast */

        /* Store result */
        vpextrq  $0, %xmm12, %rax       /* base (idx_vec) */
        /* ... logic missing here for index calculation */

        /* Actually, let's simplify: MOVMASK result is enough for small steps. */
        /* If mask != 0, we find lowest set bit */
        bsfl    %eax, %ecx
        je      .Lvector_miss

        /* Vectorized hit! idx = base_idx + offset */
        /* calculate: cur = (val + offset) - 1 + step */
        /* This logic is getting messy in comments. Let's clean up properly. */

        /* RESTART LOGIC BLOCK CLEANLY */
        /* pos is computed above */
        /* Step is computed above */

        /* Vectorized:
           Load 4 values.
           Set validity mask.
           Comparison mask.
           If Mask != 0:
             idx = cur + (lowest_set_bit - 1) + step + 1 = cur + lowest_set_bit + step
             cur = idx
             hi = idx
           Else:
             cur = cur + lowest_zero_bit + step + 1
             lo = cur
           If diff < 4:
             GO TO SCALAR
        */
8:      /* This label serves as an anchor */
        
        
        /* CLEAN REWRITE OF VECTORIZED BLOCK */
10:     /* Label for vectorized check */
        cmpq    $4, %rax               /* step >= 4 ? */
        jb      .Lscalar_check         /* if not, fallback */

        /* Vectorize */
        vmovq   %r14, %xmm12           /* Move pos to xmm12 */
        vpbroadcastq %xmm12, %ymm12   /* ymm12 = pos (broadcast) */

        vmovdqu (%rsi, %r14, 8), %ymm0 /* Load 4 values at pos */
        vpcmpgtq %ymm0, %ymm13, %ymm1  /* vals < n (significance) */
        
        /* Comparison key vs vals */
        vmovq    %r11, %xmm2           /* key to xmm2 */
        vpbroadcastq %xmm2, %ymm2    /* ymm2 = key */
        vpcmpgtq %ymm2, %ymm0, %ymm3  /* key > val */
        vpxor    %ymm11, %ymm3, %ymm3 /* val >= key */
        vpand    %ymm1, %ymm3, %ymm3  /* valid & (val >= key) */
        
        /* Extract mask */
        vpmovmskb %ymm3, %eax

        testl   %eax, %eax
        jnz     .Lvector_hit

        /* Vectorized Miss (All < key) */
        /* cur = pos + 4 (since we checked 0, 1, 2, 3 effectively) */
        /* But wait, we only checked pos..pos+3. 
           We need to advance cur past the false block. */
        leaq    4(%r14), %r9           /* lo = pos + 4 */
        /* cur = lo */
        movq    %r9, %r12
        jmp     .Lbinary_search

.Lvector_hit:
        /* Find index */
        bsfl    %eax, %ecx             /* rcl = 0..3 */
        leaq    (%r14, %rcx), %r12     /* idx = pos + rcl */
        movq    %r12, %rbx             /* hi = idx */
        /* cur = idx */
        jmp     .Lbinary_search

.Lscalar_check:
        /* Scalar check at pos */
        movq    (%rsi, %r14, 8), %rax
        cmpq    %r11, %rax
        jge     .Lscalar_hit

        /* If sorted[pos] < key */
        leaq    1(%r14), %r9           /* lo = pos + 1 */
        movq    %r9, %r12              /* cur = lo */
        jmp     .Lbinary_search

.Lscalar_hit:
        movq    %r14, %rbx             /* hi = pos */
        movq    %r14, %r12             /* cur = pos */
        jmp     .Lbinary_search

.Lno_match:
        /* cur == hi == n */
        movq    %rdi, %r12

.Lfinish_query:
        movq    %r12, (%r8, %r10, 8)   /* idx[t] = cur */

        incq    %r10
        cmpq    %rdx, %r10
        jl      .Lloop_q

        /* Restore */
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        vzeroupper
        ret

        .section        .rodata
.Lconst_vec:
        .quad   0, 1, 2, 3

