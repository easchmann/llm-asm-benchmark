/* ni_flattening.S */
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    /* 
       Arguments:
       rdi = n
       rsi = q
       rdx = flat
    */

    xor rcx, rcx               /* rcx = i = 0 */
    /* r8 will hold a pointer to the current cell's q data */
    lea r8, [rsi + 56]         /* point to q[7*(0+2)] = q[14], cell 0's base */
    /* We will manually update r8 each iteration */

.Lloop:
    cmp rcx, rdi               /* if (i >= n) done */
    jge .Ldone

    /* Load needed quantities for cell i */
    /* p[i-1] = q[7*(i+1)+4] = *(r8 - 56 + 4*8) = *(r8 - 24) */
    /* p[i]   = q[7*(i+2)+4] = *(r8 + 4*8) = *(r8 + 32) */
    /* p[i+1] = q[7*(i+3)+4] = *(r8 + 56 + 32) = *(r8 + 88) */
    /* p[i-2] = q[7*(i)+4]   = *(r8 - 56*2 + 32) = *(r8 - 80) */
    /* p[i+2] = q[7*(i+4)+4] = *(r8 + 112 + 32) = *(r8 + 144) */

    movsd xmm0, [r8 - 24]     /* p[i-1] */
    movsd xmm1, [r8 + 88]     /* p[i+1] */
    subsd xmm0, xmm1
    andpd xmm0, .Labs_mask(%rip) /* d1 = |p[i+1] - p[i-1]| */

    movsd xmm2, [r8 - 80]     /* p[i-2] */
    movsd xmm3, [r8 + 144]    /* p[i+2] */
    subsd xmm2, xmm3
    andpd xmm2, .Labs_mask(%rip) /* d2 = |p[i+2] - p[i-2]| */

    /* max(d2, 1e-99) */
    movsd xmm4, .Leps(%rip)
    maxsd xmm4, xmm2
    /* b = d1 / max(d2, 1e-99) */
    divsd xmm0, xmm4
    movsd xmm5, xmm0          /* b in xmm5 */

    /* z = d1 / (gamma[i] * p[i]) */
    movsd xmm6, [r8 + 32]     /* p[i] */
    movsd xmm7, [r8 + 48]     /* gamma[i] at offset 5*8 = 40? Actually: 
                                  density 0, vx 1, vy 2, vz 3, pressure 4, gamma 5, energy 6 
                                  so gamma at offset 5*8 = 40 bytes from start of cell */
    /* Let's correct: cell offsets are 0,8,16,24,32,40,48 */
    /* gamma = r8 + 40 */
    movsd xmm7, [r8 + 40]     
    mulsd xmm6, xmm7          /* p[i] * gamma[i] */
    movsd xmm4, xmm0          /* we need d1 again, save it */
    divsd xmm4, xmm6          /* z = d1 / (gamma*p) */

    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    movsd xmm1, .Lc85(%rip)
    subsd xmm1, xmm5          /* 0.85 - b */
    movsd xmm2, .Lc10(%rip)
    divsd xmm1, xmm2          /* (0.85 - b) / 0.10 */
    xorpd xmm3, xmm3
    maxsd xmm3, xmm1
    movsd xmm1, .Lone(%rip)
    minsd xmm1, xmm3
    movsd xmm2, xmm1          /* a in xmm2 */

    /* f = 1.0 */
    movsd xmm5, .Lone(%rip)

    /* compare u[i+1] and u[i] */
    /* u[i]   = q[7*(i+2)+1] = *(r8 + 8) */
    movsd xmm0, [r8 + 8]      /* u[i] */
    movsd xmm1, [r8 + 64]     /* u[i+1] = start+56+8 = r8+64 */
    comisd xmm1, xmm0
    jae .Lskip               /* if u[i+1] >= u[i], skip */

    /* if u[i+1] < u[i]: 
         f = max(a, min(1, (0.75 - z) / 0.50)) */
    movsd xmm3, .Lc75(%rip)
    subsd xmm3, xmm4          /* 0.75 - z */
    movsd xmm6, .Lc50(%rip)
    divsd xmm3, xmm6          /* (0.75 - z) / 0.50 */
    movsd xmm7, .Lone(%rip)
    minsd xmm7, xmm3          /* min(1, that) */
    maxsd xmm7, xmm2          /* max(a, min(...)) */
    movsd xmm5, xmm7          /* f = result */
.Lskip:
    /* flat[i] = min(1, f) */
    movsd xmm0, .Lone(%rip)
    minsd xmm0, xmm5
    movsd [rdx + rcx*8], xmm0 /* flat[i] = ... */

    /* advance i and pointer */
    inc rcx
    add r8, 56                 /* next cell's base */
    jmp .Lloop

.Ldone:
    ret

.section .rodata
.align 16
.Labs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Leps:
    .double 1e-99
.Lc85:
    .double 0.85
.Lc10:
    .double 0.10
.Lc75:
    .double 0.75
.Lc50:
    .double 0.50
.Lone:
    .double 1.0

.size ni_flattening, .-ni_flattening
.section .note.GNU-stack,"",@progbits
