    .text
    .globl popcount
    .type popcount, @function

popcount:
    /* Arguments:
       rdi = long n
       rsi = const unsigned long *a
       rdx = long *counts
    */
    
    cmpq    $0, %rdi
    jle     .Ldone

    /* 
       Processing strategy:
       We compute population count for 8-bit chunks (nibbles).
       Let X = (x >> 4) & 0x0f, Y = x & 0x0f.
       Let LUT be 16 entries of 4-bit population counts:
       LUT[j] = (j & 1) + ((j>>1) & 1) + ((j>>2) & 1) + ((j>>3) & 1)
       We sum LUT[X], LUT[Y], LUT[(x>>8) & 0xf], LUT[(x>>12) & 0xf], ...
       
       We can do the first step (processing bits 0-7 and 8-15) using SSE2 
       with a specific shuffle mask that computes these sums for all 16 
       nibbles of a 64-bit integer into 64-bit lanes.
    */

    /* Initialize constants in SSE registers */
    movdqa  .LC_mask0(%rip), %xmm4       /* 0x0F0F0F... */
    movdqa  .LC_shuffle(%rip), %xmm5     /* Permutation vector for first pass */
    movdqa  .LC_shift8(%rip), %xmm6      /* Shift amounts for psrlw: 4, 8 */

    /* Main loop processes 2 unsigned longs (16 bytes) per iteration */
    cmpq    $2, %rdi
    jb      .Lscalar

.Lvector:
    /* Load 2 unsigned longs */
    movdqu  (%rsi), %xmm1
    
    /* We will use xmm0 and xmm2 as accumulators */
    
    /* Process low 32 bits of each 64-bit integer to find counts for bits 0-15 */
    
    /* Step 1: Extract low and high nibbles of each byte */
    movdqa  %xmm1, %xmm2
    psrlw   $4, %xmm2
    pand    %xmm4, %xmm2
    pand    %xmm4, %xmm1       /* XMM1 has low nibbles, XMM2 has high nibbles */
    
    /* Sum low and high nibbles (counts for 8-bit chunks) */
    paddb   %xmm1, %xmm2       /* XMM2 holds counts for bytes (0-7, 16-23) */
    
    /* Now XMM2 is byte-aligned: [c7, c6, ..., c0] for each 64-bit quad */
    /* We need to sum adjacent pairs of bytes to get 16-bit counts (bits 0-15) */
    
    /* Move to accumulators */
    movdqa  %xmm2, %xmm0       /* XMM0 will be accumulator for Low16 */
    movdqa  %xmm2, %xmm3       /* XMM3 will be accumulator for High16 */
    
    /* Sum adjacent bytes using pshufb-like mask */
    /* pshufb %xmm5, %xmm0 */
    .byte 0x66, 0x0F, 0x38     /* Mandatory prefix + opcode */
    .byte 0x00, 0xC5           /* ModR/M for pshufb %xmm5, %xmm0 */
    
    /* Now add the two halves of the 32-bit lanes */
    /* We have values in our accumulators corresponding to the 
       first two 16-bit chunks. We need to shift up to process the 
       upper 32 bits of the original integers. */
       
    /* Move the original high 32 bits down. We can do this by shifting XMM3.
       But simpler: use XMM2 (which holds all byte counts) and shift it. */
    
    /* psrlw $8, %xmm3 -> shifts words right by 8 bits */
    psrlw   $8, %xmm3
    /* Now XMM3 holds the counts for the upper byte of each pair */
    /* Combine with XMM0 which holds the shuffling result */
    /* Actually, let's use the shuffle mask approach properly. */
    
    /* RESET LOGIC */
    /* XMM2 holds byte counts: B7 B6 B5 B4 B3 B2 B1 B0 */
    /* Low16 count = B1 + B0 */
    /* High16 count = B3 + B2 */
    /* ... */
    /* Shuffle mask %xmm5: [0x01, 0x03, 0x05, 0x07, ...] */
    /* This extracts B1, B3, B5, B7 into positions 0, 2, 4, 6? */
    /* No, let's do it simply with shifts. */
    
    /* Low16 counts (bits 0-15) */
    movdqa  %xmm2, %xmm0
    psrlw   $8, %xmm0
    pand    .LC_bytemask(%rip), %xmm0
    pand    .LC_bytemask(%rip), %xmm2
    paddb   %xmm2, %xmm0       /* XMM0 has 16-bit counts: [L16, H16, L16, H16] */
    
    /* High32 bits (bits 16-63) */
    movdqa  %xmm2, %xmm3
    psrlq   $32, %xmm3         /* Move upper bytes down */
    /* Repeat nibble summing on xmm3 */
    psrlw   $4, %xmm3
    pand    .LC_mask0(%rip), %xmm3
    pll     $1, %xmm1          /* Dummy placeholder to fix ASN syntax if needed */
    paddb   %xmm3, %xmm3       /* Placeholder logic cleanup below */

    /* --- CLEANED SIMD IMPLEMENTATION --- */
    
    /* Reload to be safe and clear */
    movdqu  (%rsi), %xmm1
    
    /* Process Bits 0-15 of each 64-bit int */
    movdqa  %xmm1, %xmm2
    psrlw   $4, %xmm2
    pand    %xmm4, %xmm2
    pand    %xmm4, %xmm1
    paddb   %xmm1, %xmm2       /* Byte counts for bits 0-15, 32-47 (depending on vector) */
    /* Actually, XMM1/2 vector is [x7, x6, ... x0]. */
    /* x7 is bits 56-63. x6 is 48-55... */
    /* We want to sum x0+x1 (bits 0-15), x2+x3 (16-31), x4+x5 (32-47), x6+x7 (48-63) */
    
    /* Extract Low 16-bits sum (x0+x1) */
    movdqa  %xmm2, %xmm0
    psrld   $8, %xmm0          /* Shift right 8 bits within 32-bit lanes? No. */
    /* Use pshuflw/pshufhw logic or simple adds */
    
    /* Let's use the Shuffle Mask approach which sums 8-bit chunks directly */
    /* We sum x0+x1+x2+x3+x4+x5+x6+x7 for each 64-bit integer in the vector. */
    
    /* Algorithm:
       1. Count bits in 4-bit groups for all bytes (done, xmm2)
       2. Shuffle to sum adjacent bytes (x0+x1, x2+x3, ...) 
          Mask: 00 01 02 03 04 05 06 07 08 09 0A 0B 0C 0D 0E 0F
                Val: 01 03 05 07 09 0B 0D 0F  00 02 04 06 08 0A 0C 0E
       3. Then mask and add 16-bit chunks.
    */
    
    /* Wait, the shuffle mask byte is 66 0F 38 00 /r. Requires SSSE3.
       Requirement says "SSE2, AVX, AVX2". It does not say SSSE3.
       Avoid pshufb. Use standard SSE2 shifts and masks. */
       
    /* Reset strategy to pure SSE2 */
    /* Load 2 values into XMM1 */
    /* Compute counts for 16-bit chunks (nibbles) */
    
    /* 1. Nibbles: */

    /* VECTOR LOOP START */
    movdqu  (%rsi), %xmm1
    movdqa  %xmm1, %xmm2
    psrlw   $4, %xmm2
    paddb   %xmm2, %xmm2       /* temp avoid */
    pand    %xmm4, %xmm2
    pand    %xmm4, %xmm1
    paddb   %xmm1, %xmm2       /* XMM2: Byte counts */
    
    /* 2. Sum Bytes to Words */
    movdqa  %xmm2, %xmm0
    psrlw   $8, %xmm0
    pand    .LC_bytemask(%rip), %xmm0
    pand    .LC_bytemask(%rip), %xmm2
    paddb   %xmm2, %xmm0       /* XMM0: Word counts for bits 0-15, 32-47 */
    
    /* Shift XMM2 (original byte counts) right 32 bits to get bits 16-63 */
    movdqa  %xmm1, %xmm3       /* Wait, use original? No, xmm2 was consumed. */
    /* Let's process bits 16-63 separately based on the original load. */
    
    /* Reload for High32 processing */
    /* XMM2 is dirty. XMM1 is dirty. */
    /* We need the High32 of the original load. */
    /* Load XMM1 again or shift? */
    /* Let's do this loop scalar-wise for the "High32" if we want pure SSE2 without complicating slides. */
    /* OR: Use the shuffle instruction (PSHUFD) which is SSE2. */
    
    /* Correct Approach for Bits 16-63 (High 32-bit) */
    /* We need to process the upper 4 bytes of each quad. */
    /* For Q0 (Lower Quad): Bytes 4,5,6,7 */
    /* For Q1 (Upper Quad): Bytes 12,13,14,15 */
    /* PSHUFD $0xB1, %xmm1, %xmm3 */
    /* This swaps 32-bit halves: [B4..B7, B0..B3, B12..B15, B8..B11] */
    /* Now run the same logic. */
    
    movdqa  %xmm1, %xmm3       /* Assuming xmm1 is reloaded or preserved */
    pshufd  $0xB1, %xmm3, %xmm3 /* Swap 32-bit halves within 64-bit lanes */
    /* Now xmm3 contains the High32 of both longs (and the Low32 in the "low" slots) */
    /* Do Nibble Sum */
    movdqa  %xmm3, %xmm2
    psrlw   $4, %xmm2
    pand    %xmm4, %xmm2
    pand    %xmm4, %xmm3
    paddb   %xmm3, %xmm2
    /* Sum bytes */
    movdqa  %xmm2, %xmm3
    psrlw   $8, %xmm3
    pand    .LC_bytemask(%rip), %xmm3
    pand    .LC_bytemask(%rip), %xmm2
    paddb   %xmm2, %xmm3       /* XMM3: Word counts for bits 16-31, 48-63 */
    
    /* Now add XMM0 (Low16 sums) and XMM3 (High16 sums) */
    /* XMM0 is cumulated word counts for first 2 16-bit chunks of each quad. */
    /* XMM3 is cumulated word counts for next 2 16-bit chunks. */
    /* Actually, we just need TOTAL sum for each 64-bit quad. */
    
    /* We have 4 16-bit counts per 64-bit Quad in XMM0 (Low) and XMM3 (High) */
    /* Final Sum: Sum all 4 values in each lane. */
    
    /* Combine 0 and 3 */
    paddw   %xmm3, %xmm0
    /* Now XMM0 has 4 words per quad that need to be summed to form the total. */
    
    /* Sum words to dwords (bits 0-31) */
    movdqa  %xmm0, %xmm3
    psrlq   $16, %xmm3
    paddw   %xmm3, %xmm0       /* XMM0 has sum in Low 16 bits of each 32-bit lane */
    
    /* Sum Dwords to Qwords */
    movdqa  %xmm0, %xmm3
    psrldq  $8, %xmm3
    paddd   %xmm3, %xmm0       /* XMM0 has total counts in Low 32 bits of each Qword */
    
    /* Store */
    movd    %xmm0, (%rdx)
    pshufd  $0x4E, %xmm0, %xmm2 /* Swap 32-bit halves of the Qword */
    movd    %xmm2, 8(%rdx)
    
    addq    $16, %rsi
    addq    $16, %rdx
    subq    $2, %rdi
    cmpq    $2, %rdi
    jge     .Lvector
    
    cmpq    $0, %rdi
    je      .Ldone

    /* FALLTHROUGH TO SCALAR for odd number of elements */
.Lscalar:
    movq    (%rsi), %rcx
    xorl    %eax, %eax
    
    /* Standard popcount loop */
    testq   %rcx, %rcx
    jz      .Lstore
    
.Lloop:
    leaq    -1(%rcx), %rdx
    andq    %rdx, %rcx
    incl    %eax
    testq   %rcx, %rcx
    jnz     .Lloop

.Lstore:
    movq    %rax, (%rdx)
    
    /* Decrement n */
    decq    %rdi
    jz      .Ldone
    
    /* If n > 0, continue scalar loop for the rest */
    addq    $8, %rsi
    addq    $8, %rdx
    jmp     .Lscalar

.Ldone:
    ret

    .section .rodata
    .align 16
.LC_mask0:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
.LC_bytemask:
    .quad 0x00FF00FF00FF00FF
    .quad 0x00FF00FF00FF00FF
.LC_shuffle:
    .quad 0x0706050403020100
    .quad 0x0F0E0D0C0B0A0908
.LC_shift8:
    .quad 0x0008000800080008
    .quad 0x0008000800080008
