    .text
    .globl trmv
trmv:
    // rdi = n, rsi = L, rdx = x, rcx = y
    // We'll use r8 as row index i, r10 = i+1
    xor %r8, %r8                // i = 0
    test %rdi, %rdi             // if n <= 0, done
    jle .Lend
.Lrowloop:
    lea 1(%r8), %r10            // r10 = i+1
    mov %r10, %r11              // r11 = i+1
    and $-4, %r11               // r11 = (i+1) & ~3  (vector count)
    vxorpd %ymm0, %ymm0, %ymm0  // sum = 0.0

    // Vector loop: j = 0 to r11-1 step 4
    xor %r9, %r9                // j=0
    test %r11, %r11
    je .Lscalar
.Lvec:
    // Load L[i][j..j+3]  -> row ptr base = rsi + 8*j
    mov %r9, %rax
    shl $3, %rax                // byte offset = 8*j
    vmovupd (%rsi,%rax), %ymm1   // L[i][j..j+3]
    vmulpd (%rdx,%rax), %ymm1, %ymm1  // multiply by x[j..j+3]
    vaddpd %ymm1, %ymm0, %ymm0   // accumulate
    add $4, %r9
    cmp %r11, %r9
    jl .Lvec

    // Reduce ymm0 (4 doubles) to scalar sum in xmm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    // The result is in low 8 bytes of xmm0 — we'll add scalar leftovers

.Lscalar:
    // Scalar tail: j = r11 .. i (inclusive)
    cmp %r10, %r11
    jge .Lstore
    movsd %xmm0, %xmm1           // keep partial sum in xmm1
    xor %r9, %r9
    // Re-do scalar loop from 0 to i — we can't skip vector partial easily
    // Simplest: run scalar loop over all and add to vector part.
    // So we recompute from scratch using scalar addition.
    // We'll sum into xmm1, beginning with 0.0.
    vxorpd %xmm0, %xmm0, %xmm0
.Lscalartail:
    mov %r9, %rax
    shl $3, %rax
    movsd (%rsi,%rax), %xmm1     // L[i][j]
    mulsd (%rdx,%rax), %xmm1     // * x[j]
    addsd %xmm1, %xmm0           // accumulate
    inc %r9
    cmp %r10, %r9                // j <= i?
    jl .Lscalartail
    // Now we have scalar sum from all j=0..i in xmm0.
    // We need to combine with vector partial (but we didn't keep it separately)
    // We'll just set y[i] = scalar sum (ignoring vector part).
    // This is correct if we want to run scalar everywhere — but we can simplify:
    // We'll skip vector reduction entirely and use scalar after vector partial.
    // Since we are already here, use full scalar result.
    movsd %xmm0, (%rcx,%r8,8)    // y[i] = sum
    jmp .Lnextrow

.Lstore:
    // no scalar tail — vector sum is complete
    vmovsd %xmm0, (%rcx,%r8,8)

.Lnextrow:
    // advance row pointer: rsi += 8*n
    mov %rdi, %rax
    shl $3, %rax
    add %rax, %rsi
    inc %r8
    cmp %rdi, %r8
    jl .Lrowloop
.Lend:
    vzeroupper
    ret
