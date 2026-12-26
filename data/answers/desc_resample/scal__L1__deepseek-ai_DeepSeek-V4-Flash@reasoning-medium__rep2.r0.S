    .text
    .globl scal
    .type scal, @function
scal:
    // rdi = n (long), xmm0 = a (double), rsi = x (double*)
    mov    rcx, rdi          // rcx = n
    mov    rdx, rcx          // rdx = n
    shr    rdx, 1            // rdx = n / 2 (number of pairs)
    and    rcx, 1            // rcx = n % 2 (remainder)

    // duplicate a in both lanes of xmm0: xmm0 = [a, a]
    movapd xmm1, xmm0        // copy a
    unpcklpd xmm0, xmm0      // xmm0 = {a, a}

    test   rdx, rdx
    jz     .Lrem             // if no pairs, go to remainder

.Lloop:
    movupd xmm2, [rsi]       // load 2 doubles
    mulpd  xmm2, xmm0        // scale both
    movupd [rsi], xmm2       // store back
    add    rsi, 16           // advance pointer by 2 doubles
    dec    rdx
    jnz    .Lloop

.Lrem:
    test   rcx, rcx          // remainder
    jz     .Ldone
    movsd  xmm2, [rsi]       // load last double
    mulsd  xmm2, xmm0        // scale (uses low 64 bits of xmm0)
    movsd  [rsi], xmm2       // store back

.Ldone:
    ret
    .size scal, .-scal
