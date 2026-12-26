        .intel_syntax noprefix
        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        // rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
        push    rbx
        push    r12
        push    r13
        push    r14
        push    r15
        push    rbp

        mov     r14, rsi            // r14 -> sorted
        mov     r13, rcx            // r13 -> keys
        mov     r12, r8             // r12 -> idx
        mov     r9, rdx             // r9  = q (number of keys to process)
        mov     r10, rdi            // r10 = n

        // Main loop over keys
.Lqloop:
        // Load current key and broadcast to ymm0
        mov     rax, [r13]          // rax = key
        vmovq   xmm0, rax
        vpbroadcastq ymm0, xmm0

        // Binary search: lo = 0, hi = n
        xor     r11, r11            // r11 = lo = 0
        mov     rbx, r10            // rbx = hi = n

        // SIMD vectorized search phase
        cmp     rbx, 32
        jl      .Lscalar

        // mid = lo + (hi - lo) / 2
        mov     rax, r11
        add     rax, rbx
        shr     rax, 1              // rax = mid

        lea     rdi, [r14 + rax*8]
        and     rdi, -32

        // Load 4 longs from aligned address
        vmovdqa ymm1, [rdi]         // ymm1 = sorted[mid_vec]
        vpcmpgtq ymm2, ymm1, ymm0   // ymm2 = (sorted[mid_vec] > key)
        vpcmpgtq ymm3, ymm0, ymm1   // ymm3 = (key > sorted[mid_vec])
        vpor    ymm3, ymm2, ymm3    // ymm3 = != 
        vptest  ymm3, ymm3
        jz      .Lsimd_done         // All 4 equal to key

        vtestps ymm2, ymm2
        jz      .Lsimd_done         // None of the 4 > key
        
        // We need to find the first element > key among the 4.
        // Convert mask to integer and count.
        vpmovq2d xmm4, ymm2         // Extract mask to 4 dwords
        movd    eax, xmm4
        and     eax, 0xF
        jz      .Lsimd_done

        // Find index of first set bit
        bsf     eax, eax

        // Calculate new lo = (aligned base index) + index + 1
        mov     rcx, rdi
        sub     rcx, r14
        shr     rcx, 3              // rcx = aligned base index
        add     rcx, rax
        inc     rcx
        mov     r11, rcx            // r11 = new lo

        // Now do a scalar binary search in [r11, rbx)
        jmp     .Lscalar_continue

.Lsimd_done:
        // If we found no elements > key in the vector, the upper bound must be above.
        // But we need to handle the case where elements < key exist.
        // Simplest: fall through to scalar with narrowed range.
        // But since we already did the comparison, we can just jump to scalar search.

.Lscalar:
        // Scalar binary search
.Lscalar_continue:
        // while (lo < hi)
.Lscalar_loop:
        cmp     r11, rbx
        jge     .Lscalar_done

        mov     rax, r11
        add     rax, rbx
        shr     rax, 1              // mid

        mov     rdx, [r14 + rax*8]  // sorted[mid]
        cmp     rdx, rax            // sorted[mid] < key ?
        // NOTE: Use the key in rax which we forgot to save. 
        // Fix: Compare sorted[mid] (rdx) with key (r8).
        // We need to reload the key.
        mov     r8, [r13]           // r8 = key (again)
        cmp     rdx, r8
        jge     .Lhigh              // if sorted[mid] >= key -> hi = mid
        lea     r11, [rax + 1]      // lo = mid + 1
        jmp     .Lscalar_loop

.Lhigh:
        mov     rbx, rax            // hi = mid
        jmp     .Lscalar_loop

.Lscalar_done:
        // Store lo
        mov     [r12], r11

        // Advance pointers
        add     r13, 8
        add     r12, 8
        dec     r9
        jnz     .Lqloop

        vzeroupper
        pop     rbp
        pop     r15
        pop     r14
        pop     r13
        pop     r12
        pop     rbx
        ret
