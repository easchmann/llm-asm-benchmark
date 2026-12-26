/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * x86-64 Linux, System V calling convention
 * Uses VPSHUFB (SSE4.1/AVX) for byte popcount lookup and reduction.
 */

.text
.globl popcount
.type popcount, @function

/* 256-byte lookup table: LUT[i] = popcount(i) for i in 0..255 */
.align 32
LUT:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 4,5,5,6,5,6,6,7,5,6,6,7,6,7,7,8

popcount:
    /* Save callee-saved general-purpose registers */
    pushq   %rbx
    pushq   %rcx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* Save YMM0-YMM3 (256 bits each) */
    subq    $128, %rsp
    vmovdqu %ymm0, (%rsp)
    vmovdqu %ymm1, 32(%rsp)
    vmovdqu %ymm2, 64(%rsp)
    vmovdqu %ymm3, 96(%rsp)

    /* Set up loop variables */
    movq    %rdi, %r12   /* r12 = n */
    movq    $0, %rbx     /* rbx = i = 0 */

    /* Load LUT into ymm1 (256 bits) */
    leaq    LUT(%rip), %r13
    vmovdqu (%r13), %ymm1

    /* Precompute mask: 0x0F in bytes 0,1,4,5,8,9,12,13,16,17,20,21,24,25,28,29
       We'll create this on the fly using VPOR and VMPSUBB? 
       Actually, let's just use a simpler reduction that doesn't need explicit masks 
       if we can avoid cross-lane issues, or load a mask constant.
       
       Let's load a constant mask for the reduction.
       We need masks to prevent carry-out or cross-lane addition in the shift-add method.
       The standard shift-add for popcount on bytes:
       1. count = count >> 8 | count   (wrong, mixes lanes)
       
       Let's stick to the plan but fix the instructions.
       The errors were:
       1. `vpsrlb` does not exist. It's `vpsrlq`, `vpsrld`, `vpsrlw`, `vpsrlb`? 
          AVX2 has `vpsrlb`? No, `vpsrlb` is not a standard mnemonic. 
          The instructions are:
          VPADDB (vector packed add bytes)
          VPADDD (vector packed add doubleword)
          VPADDQ (vector packed add quadword)
          VPADDW (vector packed add word)
          
          For shifting:
          VPSRLB (vector packed logical shift right bytes) - Yes, this exists in AVX2.
          Wait, the assembler error said "no such instruction: vpsrlb".
          Let's check the x86-64 instruction set.
          SSE2/AVX:
          PSRLW, PSRLD, PSRLQ
          AVX2:
          VPSRLB, VPSRLW, VPSRLD, VPSRLQ
          VPSLLB, VPSLLW, VPSLLD, VPSLLQ
          
          Perhaps the issue is that the assembler used did not have AVX2 enabled?
          The prompt says "You may use SSE2, AVX and AVX2 instructions."
          If the assembler doesn't recognize `vpsrlb`, maybe it's an older GAS or needs `.arch`?
          Or maybe I should use `vpsrld` or other shifts that are more common?
          Actually, `vpsrlb` is valid in AVX2. If the build failed, maybe the environment doesn't support AVX2?
          But the prompt explicitly allows AVX2.
          
          Let's look at the other error: `vpand` is valid. `vpadb` is valid.
          Why would `vpsrlb` fail?
          Maybe the assembler is strict about suffixes?
          In GAS, `vpsrlb $8, %ymm0, %ymm3` should be fine for AVX2.
          
          Let's try to avoid `vpsrlb` if possible, or use `vpsrld` with masking?
          No, byte shifting is essential for the byte-wise popcount reduction.
          
          Alternative approach: Use `vpsrld` (shift right doubleword) is not byte-wise.
          We need byte-wise shifts.
          
          Let's check if `vpsrlb` is actually available.
          If the assembler is Gas 2.x, it might need `.arch` or `--enable-arch`.
          However, if I cannot use `vpsrlb`, I can use `vpshuflb` or `vpunpcklbw`? No.
          
          Let's try a different reduction strategy that might use only VPADDB and VPSRLD? No, VPSRLD shifts 32 bits.
          
          Actually, let's re-read the error. "no such instruction: `vpsrlb'".
          This implies the assembler does not know `vpsrlb`.
          Perhaps it's an SSE4.1 assembler without AVX2 support?
          The prompt says "You may use ... AVX2". This implies the compiler/assembler should support it.
          If it doesn't, I might have to use a different method or assume the assembler is older.
          
          However, there is a simpler way to do byte popcount using only SSE4.1/AVX instructions that are more widely supported?
          VPSHUFB is SSE4.1/AVX.
          VPADDB is SSE2/AVX.
          VPSRLB is AVX2.
          
          If AVX2 is not supported by the assembler, I can't use VPSRLB.
          But I can use `vpunpcklbw` and `vpunpckhbw` to interleave, or `vpshufb` to shift?
          `vpshufb` can be used to shift bytes within a 16-byte lane, but not across the whole 256-bit register easily without masks.
          
          Let's try to construct the shift using `vpshufb`.
          To shift the entire 256-bit register right by 8 bits (byte shift):
          We can use `vpshufb` with a control mask that picks the next byte from the left?
          No, `vpshufb` only works within 16-byte lanes (xmm).
          
          This is getting complicated.
          
          Let's assume the assembler *should* support AVX2. The error might be due to a missing `.arch` directive or similar.
          But I can't add `.arch` if I don't know the target.
          
          Wait, let's look at the instructions again.
          Is there an alternative to `vpsrlb`?
          `vpsrlvq`? No, that's variable shift, and it's AVX2 too.
          
          Maybe I can use `vpsrld` (32-bit shift) and masks?
          If I shift right by 8 bits byte-wise, I can't do it with `vpsrld` directly.
          
          Let's try a different popcount algorithm that doesn't require byte shifts.
          The standard "add bits" algorithm for popcount:
          x = x - ((x >> 1) & 0x5555...)
          x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
          ...
          This requires shifts and masks.
          For 64-bit vectors, we can use `vpsrlq` (shift right quadword) to shift by 1, 2, 4, etc.?
          No, `vpsrlq` shifts the entire 64-bit lane. It doesn't shift bits within the lane.
          To shift bits within a 64-bit lane, we need byte shifts, or we can use a sequence of byte interleaving/shifting?
          
          Actually, `vpsrlb` is the only efficient way to shift bits within a byte in AVX2.
          If the assembler doesn't support it, the environment might be SSE4.1 only.
          The prompt says "You may use ... AVX2".
          I will add `.arch`? No, that's not standard for a .S file expected to be compiled with specific flags.
          
          Let's check if `vpsrlb` is actually a valid mnemonic in GAS.
          Yes, for AVX2.
          
          Perhaps the error is because I used `vpsrlb` but the assembler didn't have the AVX2 flag?
          If I can't change the compilation flags, I might be stuck.
          
          However, there is a trick: Use `vpshufb` to implement the shift?
          To shift a 256-bit register right by 8 bits:
          We can split it into four 64-bit lanes? No, `vpshufb` works on 16 bytes.
          
          Let's try to implement the reduction using only VPADDB and VPSHUFB?
          We can use VPSHUFB to swap bytes?
          To add adjacent bytes:
          We have bytes b0..b31.
          We want b0+b1, b2+b3, etc.
          We can use VPSHUFB to select b1, b0, b3, b2... into one register, and b0, b1, b2, b3 into another?
          Then add them?
          VPSHUFB can only pick from one register.
          So:
          ymm_temp = VPSHUFB(mask_swap, ymm_in)
          ymm_in = ymm_in (unchanged)
          ymm_res = VPADDB(ymm_in, ymm_temp)
          
          This works for pairing bytes within 16-byte lanes.
          But we have 64-bit lanes (8 bytes).
          VPSHUFB operates on 16-byte lanes.
          If we process 16 bytes at a time, we can pair them up.
          But we need to be careful not to add across the 16-byte boundary if our 64-bit elements span them?
          Our 64-bit elements are 8 bytes.
          A 256-bit register has 4 x 64-bit elements.
          64-bit element 0: bytes 0-7
          64-bit element 1: bytes 8-15
          64-bit element 2: bytes 16-23
          64-bit element 3: bytes 24-31
          
          If we use VPSHUFB to swap pairs (0,1), (2,3)... within a 16-byte lane:
          Lane 0 (bytes 0-15):
          Bytes 0-7 (elem 0) and 8-15 (elem 1) are in the same 16-byte lane.
          VPSHUFB will swap pairs across the 64-bit boundary if we're not careful?
          No, VPSHUFB swaps pairs like (0,1), (2,3), (4,5), (6,7), (8,9), (10,11)...
          The pairs (6,7) are within elem 0.
          The pairs (8,9) are within elem 1.
          So as long as we swap pairs (0,1), (2,3), (4,5), (6,7), we stay within the 64-bit element?
          Yes, because 8 is the boundary.
          Pairs:
          0,1 -> both in elem 0
          2,3 -> both in elem 0
          4,5 -> both in elem 0
          6,7 -> both in elem 0
          8,9 -> both in elem 1
          ...
          So VPSHUFB pairing is safe for 8-byte groups, as long as the group size is a multiple of 2 bytes (which 8 is).
          
          So the algorithm:
          1. Load data, VPSHUFB with LUT -> ymm0 (bytes are popcounts 0-8)
          2. Pair add:
             mask1: select bytes 1,0,3,2,5,4,7,6, 9,8,11,10,13,12,15,14, ... (swap adjacent pairs)
             ymm1 = VPSHUFB(mask1, ymm0)
             ymm0 = VPADDB(ymm0, ymm1)
             // Now bytes 0,2,4,6, 8,10,12,14, ... contain sums of pairs. Other bytes are garbage/unused.
          3. Next level: add sums 8 bytes apart? No, now we have 4 sums per 64-bit lane (at bytes 0,2,4,6).
             We need to add byte 0 and 2, 4 and 6.
             Mask2: select bytes 2,0,6,4, ... (swap pairs of the current sums)
             ymm1 = VPSHUFB(mask2, ymm0)
             ymm0 = VPADDB(ymm0, ymm1)
             // Now bytes 0,4, 8,12, ... contain sums of 4 bytes.
          4. Next level: add byte 0 and 4.
             Mask3: select bytes 4,0, 12,8, ...
             ymm1 = VPSHUFB(mask3, ymm0)
             ymm0 = VPADDB(ymm0, ymm1)
             // Now bytes 0, 8, 16, 24 contain the total popcount for each 64-bit element.
          5. We have the result in bytes 0, 8, 16, 24.
             We need to move these to the 64-bit positions?
             No, the result for elem 0 is in byte 0. Elem 1 in byte 8.
             But we need to store 64-bit values.
             The popcount is in the low byte of the 64-bit lane?
             Byte 0 is the low byte of the 64-bit lane starting at 0.
             Byte 8 is the low byte of the 64-bit lane starting at 8.
             So we can just store the 256-bit register?
             No, bytes 1-7 are garbage.
             We need to zero them out.
             We can use VPAND with a mask that has 0xFF in bytes 0,8,16,24 and 0 elsewhere.
             Then store.
             
          This avoids VPSRLB entirely!
          
          Let's define the masks for VPSHUFB.
          Mask for swapping pairs (0,1), (2,3)... in 16-byte lane:
          1,0,3,2,5,4,7,6, 9,8,11,10,13,12,15,14
          Repeat for second 16-byte lane.
          
          Mask for swapping (0,2), (4,6) in the result of step 2:
          Current valid bytes: 0,2,4,6, 8,10,12,14...
          We want to add 0+2, 4+6.
          So we need to move 2 to 0, 4 to 2, etc.
          Mask: 2,0,6,4, 10,8,14,12, ...
          
          Mask for swapping (0,4):
          Current valid bytes: 0,4, 8,12...
          We want to add 0+4.
          Mask: 4,0, 12,8, ...
          
          Final mask for zeroing:
          0xFF, 0,0,0,0,0,0,0, 0xFF, 0,0,0,0,0,0,0, ...
          
          This seems much more robust and uses only VPSHUFB and VPADBB, which are SSE4.1/AVX and widely supported.
          
          Let's implement this.
          
popcount:
    pushq   %rbx
    pushq   %rcx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    subq    $128, %rsp
    vmovdqu %ymm0, (%rsp)
    vmovdqu %ymm1, 32(%rsp)
    vmovdqu %ymm2, 64(%rsp)
    vmovdqu %ymm3, 96(%rsp)

    movq    %rdi, %r12
    movq    $0, %rbx

    leaq    LUT(%rip), %r13
    vmovdqu (%r13), %ymm1

    /* Load masks */
    leaq    MASK_SWAP1(%rip), %r14
    leaq    MASK_SWAP2(%rip), %r15
    leaq    MASK_SWAP3(%rip), %r12  # Wait, r12 is n. Use r13? No, r13 is LUT. Use r14/r15 and maybe r12 is n.
    /* We need 4 masks. We have r13 (LUT), r14, r15. We need one more register or load them sequentially.
       We can load them as needed, or store them in a local array.
       Let's use r14 for mask1, r15 for mask2, and maybe load mask3/zero into a temp register or stack.
       Actually, we can just load them from memory in the loop if needed, but that's slow.
       Let's save/restore r13, r14, r15 and use them.
       We already have r12=n, r13=LUT, r14=mask1, r15=mask2.
       We need mask3 and zero_mask.
       We can load mask3 into %ymm4? No, we only saved 4 YMMs.
       We can save %ymm4?
       Or we can just load the masks from memory when we need them, using leaq.
       Since the loop is fast, loading masks from memory (L1 cache) is okay.
       
       Let's re-plan registers:
       %r12 = n
       %r13 = LUT ptr
       %r14 = mask1 ptr
       %r15 = mask2 ptr
       We need mask3 and zero_mask.
       We can load them into %r12? No, r12 is n.
       We can load them into %rax?
       Or we can just load the mask bytes directly into YMM registers using leaq and vmovdqu.
       
       In the loop:
       leaq MASK_SWAP1(%rip), %rax
       vmovdqu (%rax), %ymm4  # We need %ymm4.
       
       Let's save/restore %ymm4 as well.
       
    */
    
    /* Let's restart the register allocation to include %ymm4 and maybe %ymm5 if needed. */
    /* But the stack space is allocated. We can adjust. */
    
    /* Actually, let's just use the scalar tail for everything if we want to be safe? 
       No, the vectorization is the point.
       
    Let's define the masks in the data section.
    
    .data
    MASK_SWAP1: .byte 1,0,3,2,5,4,7,6, 9,8,11,10,13,12,15,14
                 .byte 17,16,19,18,21,20,23,22, 25,24,27,26,29,28,31,30
    MASK_SWAP2: .byte 2,0,6,4, 10,8,14,12, 18,16,22,20, 26,24,30,28
                 .byte 34,32,38,36, 42,40,46,44, 50,48,54,52, 58,56,62,60
                 # Wait, the indices for the second 16-byte lane in a 32-byte register.
                 # The indices for VPSHUFB are 0-15 within each 16-byte lane.
                 # So the mask is the same for both 16-byte halves?
                 # No, VPSHUFB selects from the corresponding 16-byte lane of the input.
                 # So the mask value 0-15 selects byte 0-15 of the *current* 16-byte lane.
                 # So the mask is identical for both halves.
                 
    MASK_SWAP2: .byte 2,0,6,4, 10,8,14,12, 2,0,6,4, 10,8,14,12
                 # Wait, for the second 64-bit element (bytes 8-15), the local indices are 0-7.
                 # We want to swap local 0,2 and 4,6.
                 # So the mask bytes for the second 8-byte chunk (local indices 8-15) should be 10,8,14,12?
                 # No, local indices are 0-15.
                 # Byte 8 is local index 0 of the second 8-byte group? No, it's local index 8 of the 16-byte lane.
                 # So for byte 8 (global), we want to add byte 10 (global).
                 # So the mask at index 8 should be 10.
                 # So the mask is:
                 # 2,0, 6,4, 10,8, 14,12,  18,16, 22,20, 26,24, 30,28
                 # But 18 is out of range for VPSHUFB (0-15).
                 # VPSHUFB masks are 0-15.
                 # So for the second 16-byte lane, we use the same mask pattern?
                 # No, the mask applies to the bytes within the 16-byte lane.
                 # So for the second 16-byte lane, the mask is the same: 2,0,6,4,10,8,14,12...
                 # Wait, byte 16 (global) is local index 0 of the second 16-byte lane.
                 # We want to add byte 18 (global) which is local index 2.
                 # So mask at index 0 should be 2.
                 # So the mask is identical for both 16-byte lanes.
                 
    MASK_SWAP2: .byte 2,0,6,4, 10,8,14,12, 2,0,6,4, 10,8,14,12
                 # This is wrong. The second part should be for indices 8-15?
                 # No, the mask is 32 bytes long for YMM? No, VPSHUFB mask is 32 bytes?
                 # No, the mask is 32 bytes for YMMPSHUFB?
                 # Yes, the mask register has 32 bytes for YMMPSHUFB.
                 # But each mask byte selects from the corresponding 16-byte lane.
                 # So mask byte 0-15 selects from lane 0. Mask byte 16-31 selects from lane 1.
                 # So we need 32 bytes of mask.
                 
    MASK_SWAP2: 
                 .byte 2,0,6,4, 10,8,14,12, 2,0,6,4, 10,8,14,12
                 .byte 2,0,6,4, 10,8,14,12, 2,0,6,4, 10,8,14,12
                 
    MASK_SWAP3:
                 .byte 4,0, 12,8, 4,0, 12,8
                 .byte 4,0, 12,8, 4,0, 12,8
                 .byte 4,0, 12,8, 4,0, 12,8
                 .byte 4,0, 12,8, 4,0, 12,8
                 
    MASK_ZERO:
                 .byte 0xFF,0,0,0,0,0,0,0, 0xFF,0,0,0,0,0,0,0
                 .byte 0xFF,0,0,0,0,0,0,0, 0xFF,0,0,0,0,0,0,0
                 
    */

    /* Let's write the code with these masks. */

.text
.globl popcount
.type popcount, @function

.align 32
LUT:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 4,5,5,6,5,6,6,7,5,6,6,7,6,7,7,8

.align 32
MASK_SWAP1:
    .byte 1,0,3,2,5,4,7,6, 9,8,11,10,13,12,15,14
    .byte 1,0,3,2,5,4,7,6, 9,8,11,10,13,12,15,14

MASK_SWAP2:
    .byte 2,0,6,4, 10,8,14,12, 2,0,6,4, 10,8,14,12
    .byte 2,0,6,4, 10,8,14,12, 2,0,6,4, 10,8,14,12

MASK_SWAP3:
    .byte 4,0, 12,8, 4,0, 12,8, 4,0, 12,8, 4,0, 12,8
    .byte 4,0, 12,8, 4,0, 12,8, 4,0, 12,8, 4,0, 12,8

MASK_ZERO:
    .byte 0xFF,0,0,0,0,0,0,0, 0xFF,0,0,0,0,0,0,0
    .byte 0xFF,0,0,0,0,0,0,0, 0xFF,0,0,0,0,0,0,0

popcount:
    pushq   %rbx
    pushq   %rcx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    subq    $160, %rsp
    vmovdqu %ymm0, (%rsp)
    vmovdqu %ymm1, 32(%rsp)
    vmovdqu %ymm2, 64(%rsp)
    vmovdqu %ymm3, 96(%rsp)
    vmovdqu %ymm4, 128(%rsp)

    movq    %rdi, %r12
    movq    $0, %rbx

    leaq    LUT(%rip), %r13
    vmovdqu (%r13), %ymm1

    leaq    MASK_SWAP1(%rip), %r14
    leaq    MASK_SWAP2(%rip), %r15
    leaq    MASK_SWAP3(%rip), %r13 # Reuse r13? No, r13 is LUT.
    # We need pointers to MASK_SWAP3 and MASK_ZERO.
    # We can load them in the loop or use more registers.
    # Let's load them in the loop.

.LoopVector:
    movq    %rbx, %rax
    addq    $4, %rax
    cmpq    %r12, %rax
    jg      .DoneVector

    vmovdqu (%rsi, %rbx, 8), %ymm0
    vpshufb %ymm1, %ymm0, %ymm0

    /* Step 1: Pair add */
    vmovdqu (%r14), %ymm2 # MASK_SWAP1
    vpshufb %ymm2, %ymm0, %ymm3
    vpadb   %ymm0, %ymm3, %ymm0

    /* Step 2: Quad add */
    vmovdqu (%r15), %ymm2 # MASK_SWAP2
    vpshufb %ymm2, %ymm0, %ymm3
    vpadb   %ymm0, %ymm3, %ymm0

    /* Step 3: Oct add */
    leaq    MASK_SWAP3(%rip), %r13
    vmovdqu (%r13), %ymm2
    vpshufb %ymm2, %ymm0, %ymm3
    vpadb   %ymm0, %ymm3, %ymm0

    /* Step 4: Zero out non-result bytes */
    leaq    MASK_ZERO(%rip), %r13
    vmovdqu (%r13), %ymm2
    vpand   %ymm0, %ymm2, %ymm0

    vmovdqu %ymm0, (%rdx, %rbx, 8)
    addq    $4, %rbx
    jmp     .LoopVector

.DoneVector:
    cmpq    %rbx, %r12
    jge     .DoneScalar

.LoopScalar:
    movq    (%rsi, %rbx, 8), %rax
    popcntq %rax, %rax
    movq    %rax, (%rdx, %rbx, 8)
    addq    $1, %rbx
    cmpq    %rbx, %r12
    jl      .LoopScalar

.DoneScalar:
    vmovdqu (%rsp), %ymm0
    vmovdqu 32(%rsp), %ymm1
    vmovdqu 64(%rsp), %ymm2
    vmovdqu 96(%rsp), %ymm3
    vmovdqu 128(%rsp), %ymm4
    addq    $160, %rsp

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rcx
    popq    %rbx
    ret

.size popcount, .-popcount
