.globl popcount
.text

popcount:
    // %rdi = n, %rsi = a, %rdx = counts
    // Check if we can run the vector loop
    cmp $4, %rdi
    jl .Ltail_init

.Lvector_loop:
    // Process 4 elements (32 bytes).
    // %xmm0 - Block A (2 elements)
    // %xmm4 - Block B (2 elements)
    
    // --- Block A ---
    movdqu (%rsi), %xmm0
    // Step 1
    movdqa %xmm0, %xmm1
    psrld $1, %xmm1
    pand .Lmask_low_odd(%rip), %xmm1
    psubd %xmm1, %xmm0
    // Step 2
    movdqa %xmm0, %xmm1
    psrld $2, %xmm1
    pand .Lmask_quads(%rip), %xmm1
    pand .Lmask_quads(%rip), %xmm0
    paddd %xmm1, %xmm0
    // Step 3
    movdqa %xmm0, %xmm1
    psrld $4, %xmm1
    paddd %xmm1, %xmm0
    pand .Lmask_octets(%rip), %xmm0
    // Step 4
    movdqa %xmm0, %xmm1
    psrld $8, %xmm1
    paddb %xmm1, %xmm0
    // xmm0: [SumA0, SumA1, SumA2, SumA3] (top 24 bits are 0)
    
    // --- Block B ---
    movdqu 16(%rsi), %xmm4
    movdqa %xmm4, %xmm5
    psrld $1, %xmm5
    pand .Lmask_low_odd(%rip), %xmm5
    psubd %xmm5, %xmm4
    
    movdqa %xmm4, %xmm5
    psrld $2, %xmm5
    pand .Lmask_quads(%rip), %xmm5
    pand .Lmask_quads(%rip), %xmm4
    paddd %xmm5, %xmm4
    
    movdqa %xmm4, %xmm5
    psrld $4, %xmm5
    paddd %xmm5, %xmm4
    pand .Lmask_octets(%rip), %xmm4
    
    movdqa %xmm4, %xmm5
    psrld $8, %xmm5
    paddb %xmm5, %xmm4
    // xmm4: [SumB0, SumB1, SumB2, SumB3]
    
    // --- Combination ---
    // We have 8 dword values in xmm0 and xmm4.
    // We want 4 qword values: (SumA0+SumA1), (SumA2+SumA3), (SumB0+SumB1), (SumB2+SumB3).
    
    // Use `psrldq $4` then `paddd` to add adjacent dwords.
    // Then mask.
    
    // For Block A (xmm0):
    movdqa %xmm0, %xmm1
    pslldq $4, %xmm1        // [0, A0, A1, A2]
    paddd %xmm1, %xmm0      // [A0, A0+A1, A1+A2, A2+A3]
    
    // For Block B (xmm4):
    movdqa %xmm4, %xmm5
    pslldq $4, %xmm5
    paddd %xmm5, %xmm4
    
    // Now delete D0 and D2 from xmm0 and xmm4 using mask.
    // Mask: 00000000 FFFFFFFF 00000000 FFFFFFFF (dwords 1, 3 kept)
    pand .Lmask_odd_dwords(%rip), %xmm0
    pand .Lmask_odd_dwords(%rip), %xmm4
    
    // xmm0: [0, A0+A1, 0, A2+A3]
    // xmm4: [0, B0+B1, 0, B2+B3]
    
    // Shift right 4 bytes.
    psrldq $4, %xmm0
    psrldq $4, %xmm4
    
    // Now xmm0: [A0+A1, 0, A2+A3, 0]
    // Now xmm4: [B0+B1, 0, B2+B3, 0]
    
    // Store results to counts
    movd %xmm0, (%rdx)      // counts[0]
    
    movdqa %xmm0, %xmm1
    psrldq $8, %xmm1        // Shift 8 bytes: [A2+A3, 0, 0, 0]
    movd %xmm1, 8(%rdx)     // counts[1]
    
    movd %xmm4, 16(%rdx)    // counts[2]
    movdqa %xmm4, %xmm5
    psrldq $8, %xmm5
    movd %xmm5, 24(%rdx)    // counts[3]
    
    // Update pointers
    add $32, %rsi
    add $32, %rdx
    sub $4, %rdi            // Decrement n by 4
    
    cmp $4, %rdi
    jge .Lvector_loop       // Loop while n >= 4
    
    // --- Tail (n = 1, 2, 3) ---
.Ltail_init:
    test %rdi, %rdi
    jz .Ldone
    
.Ltail_loop:
    // Process 1 element
    movq (%rsi), %rax       // Load a[i]
    
    // Integer Popcount (64-bit)
    movq %rax, %rcx
    shr $1, %rcx
    movabs $0x5555555555555555, %r8
    and %r8, %rcx
    sub %rcx, %rax
    
    movq %rax, %rcx
    shr $2, %rcx
    movabs $0x3333333333333333, %r8
    and %r8, %rcx
    and %r8, %rax
    add %rcx, %rax
    
    movq %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    movabs $0x0F0F0F0F0F0F0F0F, %r8
    and %r8, %rax
    
    movq %rax, %rcx
    shr $8, %rcx
    add %rcx, %rax
    
    movq %rax, %rcx
    shr $16, %rcx
    add %rcx, %rax
    
    movq %rax, %rcx
    shr $32, %rcx
    add %rcx, %rax
    
    movq %rax, (%rdx)       // Store counts[i]
    
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Ltail_loop

.Ldone:
    ret

    // Alignment and Constants
    // We must place data in .rodata or .text with alignment.
    // Since this is a .S file, use .section .rodata.literals or just aligned in .text.
    
.section .rodata
.align 16
.Lmask_low_odd:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
.Lmask_quads:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
.Lmask_octets:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
.Lmask_odd_dwords:
    .quad 0x00000000FFFFFFFF  // Dword 1
    .quad 0x00000000FFFFFFFF  // Dword 3
