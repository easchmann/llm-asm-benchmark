.globl popcount
.text

popcount:
    // %rdi = n, %rsi = a, %rdx = counts
    cmp $4, %rdi
    jl .Ltail_init

.Lvector_loop:
    // Process 4 elements (32 bytes).
    // Block A: first 2 elements (16 bytes)
    movdqu (%rsi), %xmm0
    movdqu %xmm0, %xmm1
    psrld $1, %xmm1
    pand .Lmask_low_odd(%rip), %xmm1
    psubd %xmm1, %xmm0
    
    movdqu %xmm0, %xmm1
    psrld $2, %xmm1
    pand .Lmask_quads(%rip), %xmm1
    pand .Lmask_quads(%rip), %xmm0
    paddd %xmm1, %xmm0
    
    movdqu %xmm0, %xmm1
    psrld $4, %xmm1
    paddd %xmm1, %xmm0
    pand .Lmask_octets(%rip), %xmm0
    
    movdqu %xmm0, %xmm1
    psrld $8, %xmm1
    paddb %xmm1, %xmm0
    // xmm0: two 64-bit popcounts in low 64-bit lanes
    
    // Block B: next 2 elements
    movdqu 16(%rsi), %xmm4
    movdqu %xmm4, %xmm5
    psrld $1, %xmm5
    pand .Lmask_low_odd(%rip), %xmm5
    psubd %xmm5, %xmm4
    
    movdqu %xmm4, %xmm5
    psrld $2, %xmm5
    pand .Lmask_quads(%rip), %xmm5
    pand .Lmask_quads(%rip), %xmm4
    paddd %xmm5, %xmm4
    
    movdqu %xmm4, %xmm5
    psrld $4, %xmm5
    paddd %xmm5, %xmm4
    pand .Lmask_octets(%rip), %xmm4
    
    movdqu %xmm4, %xmm5
    psrld $8, %xmm5
    paddb %xmm5, %xmm4
    // xmm4: two 64-bit popcounts in low 64-bit lanes
    
    // Store results
    movdqu %xmm0, (%rdx)       // counts[0], counts[1] (64-bit each)
    movdqu %xmm4, 16(%rdx)     // counts[2], counts[3] (64-bit each)
    
    // Update pointers
    add $32, %rsi
    add $32, %rdx
    sub $4, %rdi
    
    cmp $4, %rdi
    jge .Lvector_loop
    
    // --- Tail ---
.Ltail_init:
    test %rdi, %rdi
    jz .Ldone
    
.Ltail_loop:
    movq (%rsi), %rax
    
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
    
    movq %rax, (%rdx)
    
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Ltail_loop

.Ldone:
    ret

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
