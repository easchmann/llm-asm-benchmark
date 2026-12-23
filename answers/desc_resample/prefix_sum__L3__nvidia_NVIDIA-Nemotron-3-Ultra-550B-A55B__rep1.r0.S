.section .text
.globl prefix_sum
.type prefix_sum, @function
.cfi_startproc
prefix_sum:
    // rdi = n, rsi = a, rdx = out
    // Use r8 as running carry (caller‑saved)
    xor     r8, r8                // carry = 0

    // Process two elements per iteration (128‑bit SSE2)
    mov     rcx, rdi
    shr     rcx, 1                // rcx = n / 2
    test    rcx, rcx
    jz      .Lremainder           // no full pairs

.Lpair_loop:
    // Load two longs from a
    movupd  xmm0, [rsi]           // xmm0 = [a0, a1]

    // Inclusive prefix within the pair: [a0, a0+a1]
    movdqa  xmm1, xmm0
    pslldq  xmm1, 8               // xmm1 = [0, a0]
    paddq   xmm0, xmm1            // xmm0 = [a0, a0+a1]

    // Add previous carry to both elements
    movq    xmm1, r8              // low 64 bits = carry
    punpcklqdq xmm1, xmm1         // broadcast carry to both slots
    paddq   xmm0, xmm1            // xmm0 = [carry+a0, carry+a0+a1]

    // Store results
    movupd  [rdx], xmm0

    // Update carry = last element of the pair (high 64 bits of xmm0)
    movhlps xmm1, xmm0            // xmm1[63:0] = xmm0[127:64]
    movq    r8, xmm1              // r8 = new carry

    // Advance pointers
    add     rsi, 16
    add     rdx, 16
    dec     rcx
    jnz     .Lpair_loop

.Lremainder:
    // If n is odd, process the last element
    test    rdi, 1
    jz      .Ldone
    mov     rax, [rsi]
    add     rax, r8
    mov     [rdx], rax

.Ldone:
    ret
.cfi_endproc
.size prefix_sum, .-prefix_sum
