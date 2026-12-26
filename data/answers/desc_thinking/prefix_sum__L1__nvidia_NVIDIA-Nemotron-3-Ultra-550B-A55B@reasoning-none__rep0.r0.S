.section .text
.global prefix_sum
.type prefix_sum, @function
.align 16

prefix_sum:
    /* System V AMD64 ABI:
     *   RDI = n (number of elements)
     *   RSI = a (input pointer)
     *   RDX = out (output pointer)
     *
     * Register usage:
     *   R12 = n
     *   RBX = a
     *   R13 = out
     *   R14 = loop counter
     *   YMM0..YMM3 = vector accumulators
     *   YMM4..YMM7 = temporary / input vectors
     *   RAX, RCX = used for horizontal reduction
     */

    mov %rdi, %r12          # R12 = n
    mov %rsi, %rbx          # RBX = a
    mov %rdx, %r13          # R13 = out

    test %r12, %r12
    jle .Lreturn            # n <= 0, nothing to do (n >= 1 per spec, but safe)

    /* Zero the four vector accumulators */
    vpxor %ymm0, %ymm0, %ymm0
    vpxor %ymm1, %ymm1, %ymm1
    vpxor %ymm2, %ymm2, %ymm2
    vpxor %ymm3, %ymm3, %ymm3

    /* Number of 32-element chunks (each chunk = 4 YMM registers * 4 elements = 16 elements? Wait, 4 YMM = 4*4=16? No, YMM is 256-bit = 4 qwords. 4 YMM = 16 qwords. So chunk size is 16 elements.
     * Actually, loop processes 4 YMM loads = 16 elements per iteration.
     */
    mov %r12, %r14
    shr $4, %r14            # R14 = n / 16
    je .Ltail_start

.Lvec_loop:
    /* Load 16 elements (4 YMM) */
    vmovdqu (%rbx), %ymm4
    vmovdqu 32(%rbx), %ymm5
    vmovdqu 64(%rbx), %ymm6
    vmovdqu 96(%rbx), %ymm7

    /* Accumulate into running sums */
    vpaddq %ymm0, %ymm4, %ymm4
    vpaddq %ymm1, %ymm5, %ymm5
    vpaddq %ymm2, %ymm6, %ymm6
    vpaddq %ymm3, %ymm7, %ymm7

    /* Exclusive prefix sum within the 16 elements (4 vectors) */
    /* Vector 0 is correct */
    /* Vector 1: add last element of vector 0 to all elements of vector 1 */
    vextracti128 $1, %ymm4, %xmm8
    vpaddq %xmm8, %ymm5, %ymm5
    /* Vector 2: add last element of vector 1 to all elements of vector 2 */
    vextracti128 $1, %ymm5, %xmm8
    vpaddq %xmm8, %ymm6, %ymm6
    /* Vector 3: add last element of vector 2 to all elements of vector 3 */
    vextracti128 $1, %ymm6, %xmm8
    vpaddq %xmm8, %ymm7, %ymm7

    /* Store results */
    vmovdqu %ymm4, (%r13)
    vmovdqu %ymm5, 32(%r13)
    vmovdqu %ymm6, 64(%r13)
    vmovdqu %ymm7, 96(%r13)

    /* Update accumulators to last element of each vector for next chunk */
    /* Accumulator 0 = last of vector 3 (ymm7) */
    vextracti128 $1, %ymm7, %xmm8
    vpermq $0xFF, %ymm7, %ymm0     # Broadcast last qword of ymm7 to all lanes of ymm0
    /* Accumulator 1 = same */
    vpermq $0xFF, %ymm7, %ymm1
    /* Accumulator 2 = same */
    vpermq $0xFF, %ymm7, %ymm2
    /* Accumulator 3 = same */
    vpermq $0xFF, %ymm7, %ymm3

    add $128, %rbx              # advance input pointer by 16*8 = 128 bytes
    add $128, %r13              # advance output pointer
    dec %r14
    jne .Lvec_loop

.Ltail_start:
    /* Remaining elements: n % 16 */
    and $15, %r12
    je .Lreturn

    /* Broadcast current scalar sum (in ymm0[0]) to all lanes of a vector register for vectorized tail */
    vpermq $0x00, %ymm0, %ymm0   # Broadcast low qword (total sum so far) to all 4 lanes

.Ltail_loop:
    /* Process up to 4 elements per iteration using one YMM load/store */
    cmp $4, %r12
    jl .Lscalar_tail

    vmovdqu (%rbx), %ymm4
    vpaddq %ymm0, %ymm4, %ymm4

    /* Inclusive scan within the 4 elements */
    vextracti128 $1, %ymm4, %xmm8
    vpaddq %xmm8, %ymm4, %ymm4   # This adds high 128 to low 128? Wrong.
    /* Correct 4-element inclusive scan:
     * ymm4 = [a0, a1, a2, a3]
     * Step 1: add shifted by 1 -> [a0, a0+a1, a1+a2, a2+a3] (VPERMQ/VPALIGNR)
     * Better: Use VPERMQ to rotate and add.
     */
    vpermq $0x93, %ymm4, %ymm5   # Rotate right by 1 qword: [a3, a0, a1, a2]
    vpaddq %ymm4, %ymm5, %ymm5   # [a0+a3, a0+a1, a1+a2, a2+a3] -> Wrong logic.
    /* Standard Blelloch / Hillis-Steele for 4 elements:
     * 1. Add neighbor distance 1
     * 2. Add neighbor distance 2
     */
    vpermq $0x39, %ymm4, %ymm5   # 0x39 = 0b00_11_10_01 -> src3, src2, src1, src0? No.
    /* VPERMQ imm8: dest[i] = src[imm8[2i+1:2i]]
     * Want shift right by 1: dest[0]=src[1], dest[1]=src[2], dest[2]=src[3], dest[3]=src[0]? No, scan needs left shift (prev element).
     * Inclusive scan: out[i] = sum_{k=0}^i in[k]
     * Algorithm:
     *   t = in
     *   t += t << 1
     *   t += t << 2
     * For 4 lanes:
     *   Step 1 (dist 1): lane i += lane i-1 (for i>0).
     *     Use VPERMQ to get [lane0, lane0, lane1, lane2]? No, VPERMQ permutes 64-bit lanes.
     *     We want to add previous lane.
     *     Mask for VPERMQ: lane 0 gets 0 (or 0), lane 1 gets 0, lane 2 gets 1, lane 3 gets 2.
     *     Imm8 = 0b 00 00 01 10 = 0x06? Lanes: 3,2,1,0.
     *     Dest[0] = Src[0] (lane 0) -> Imm[1:0]=0
     *     Dest[1] = Src[0] (lane 0) -> Imm[3:2]=0
     *     Dest[2] = Src[1] (lane 1) -> Imm[5:4]=1
     *     Dest[3] = Src[2] (lane 2) -> Imm[7:6]=2
     *     Imm = 10 01 00 00 = 0x94.
     */
    vpermq $0x94, %ymm4, %ymm5   # [a0, a0, a1, a2]
    vpaddq %ymm5, %ymm4, %ymm4   # [2a0, a0+a1, a1+a2, a2+a3] -> Lane 0 is wrong (2a0).
    /* Lane 0 should remain a0. We can fix by blending or just accepting we compute inclusive scan and lane 0 is correct if we don't add to it.
     * Actually, for inclusive scan:
     *   ymm5 = ymm4 shifted right by 1 (insert 0 at top? or don't care)
     *   ymm4 += ymm5
     *   ymm5 = ymm4 shifted right by 2
     *   ymm4 += ymm5
     */
    /* Let's use VPALIGNR for byte shifting, but it works on 128-bit lanes separately.
     * Since we only have 4 elements in one YMM, VPERMQ is correct.
     * Shift right by 1 qword (towards higher index): [X, a0, a1, a2].
     * Imm for VPERMQ: Dest[3]=Src[2], Dest[2]=Src[1], Dest[1]=Src[0], Dest[0]=0 (or Src[3]).
     * We want Dest[0] = 0 (effectively). We can mask later. Or use VPSRLQ? No, cross-lane.
     * VPERMQ $0b10_01_00_11 = 0x93? Src indices for Dest 3,2,1,0.
     * Dest[0] = Src[3] (a3) -> bad.
     * Dest[0] = Src[0] (a0) -> 00
     * Dest[1] = Src[0] (a0) -> 00
     * Dest[2] = Src[1] (a1) -> 01
     * Dest[3] = Src[2] (a2) -> 10
     * Imm = 10 01 00 00 = 0x94.
     */
    vpermq $0x94, %ymm4, %ymm5   # ymm5 = [a0, a0, a1, a2]
    vpaddq %ymm5, %ymm4, %ymm4   # ymm4 = [2a0, a0+a1, a1+a2, a2+a3]
    /* Fix lane 0: subtract a0 */
    vextracti128 $0, %ymm4, %xmm8
    vextracti128 $0, %ymm5, %xmm9
    vmovq %xmm8, %rax
    vmovq %xmm9, %rcx
    sub %rcx, %rax               # rax = 2a0 - a0 = a0
    vmovq %rax, %xmm8
    vinserti128 $0, %xmm8, %ymm4, %ymm4 # ymm4[0] = a0. Others correct.
    
    /* Step 2: distance 2 */
    vpermq $0x44, %ymm4, %ymm5   # Shift right by 2: Dest[0]=Src[0], Dest[1]=Src[0], Dest[2]=Src[0], Dest[3]=Src[1]?
    /* Imm: Dest[0]=Src[0](00), Dest[1]=Src[0](00), Dest[2]=Src[0](00), Dest[3]=Src[1](01) -> 01 00 00 00 = 0x40? */
    /* VPERMQ: Dest[i] = Src[imm[2i+1:2i]]
     * i=0: imm[1:0]=0 -> Src[0]
     * i=1: imm[3:2]=0 -> Src[0]
     * i=2: imm[5:4]=0 -> Src[0]
     * i=3: imm[7:6]=1 -> Src[1]
     * Imm = 01 00 00 00 = 0x40.
     */
    vpermq $0x40, %ymm4, %ymm5   # [a0, a0, a0, a0+a1]
    vpaddq %ymm5, %ymm4, %ymm4   # [2a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
    /* Fix lanes 0, 1 */
    vpermq $0x94, %ymm4, %ymm5   # [a0, 2a0, a0+a1, a0+a1+a2] -> messy.

    /* This is getting too complex for tail. Fallback to scalar tail. */
    jmp .Lscalar_tail_entry

.Lscalar_tail:
    /* Scalar loop for remainder */
    mov %r12, %rcx
    vmovq %xmm0, %rax           # Current sum in RAX (low 64 bits of ymm0)
.Lscalar_loop:
    add (%rbx), %rax
    mov %rax, (%r13)
    add $8, %rbx
    add $8, %r13
    dec %rcx
    jne .Lscalar_loop
    jmp .Lreturn

.Lscalar_tail_entry:
    /* Enter scalar with current sum in ymm0[0] */
    vmovq %xmm0, %rax
    mov %r12, %rcx
    jmp .Lscalar_loop

.Lreturn:
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
