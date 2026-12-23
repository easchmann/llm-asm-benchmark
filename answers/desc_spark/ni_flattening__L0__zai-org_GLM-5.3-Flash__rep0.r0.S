/*
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * Computes the Chombo/AMR-style "flattening" coefficient for each of the
 * n interior cells, using guard cells only to build the pressure / velocity
 * stencils.
 *
 * Memory layout of q: 7 doubles per cell, cells -2 .. n+1:
 *   Q(i,v) = q[7*(i+2)+v], v in {DENS,VELX,VELY,VELZ,PRES,GAMC,RHOE}
 *   (offsets relative to 7*i:  DENS 0, VELX 1, .., PRES 4, GAMC 5, RHOE 6)
 *
 * Per cell i:
 *   dp  = |Q(i+1,PRES) - Q(i-1,PRES)|
 *   dp2 = |Q(i+2,PRES) - Q(i-2,PRES)|
 *   b   = dp / max(dp2, 1e-99)
 *   z   = dp / (Q(i,GAMC) * Q(i,PRES))
 *   a   = clamp((0.85 - b) / 0.10, 0, 1)
 *   f   = 1.0
 *   if (Q(i+1,VELX) < Q(i,VELX)):
 *       fz = min((0.75 - z) / 0.50, 1.0)     // only upper clamp
 *       f  = max(a, fz)
 *   flat[i] = min(f, 1.0)
 *
 * The arithmetic is performed in exactly the same order as the C code
 * (including division by the constants 0.10 and 0.50) so the results are
 * bit-identical to the scalar reference implementation.
 *
 * GNU assembler, AT&T syntax, x86-64 System V. Uses SSE2 + one AVX
 * instruction (vblendvpd). No calls, no AVX-512.
 */

    .text
    .globl  ni_flattening
    .type   ni_flattening, @function

ni_flattening:
    mov     %rdi, %rcx              # rcx = n
    test    %rcx, %rcx
    je      .Ldone                  # robustness: n == 0 -> nothing to do
    xor     %eax, %eax              # rax = 7*i  (byte offset of cell i base in q)

    /* Load constants once */
    movapd  abs_mask(%rip), %xmm8   # |x| mask
    movsd   c_one(%rip), %xmm9      # 1.0
    movsd   c_tiny(%rip), %xmm10    # 1e-99
    movsd   c_085(%rip), %xmm11     # 0.85
    movsd   c_010(%rip), %xmm12     # 0.10
    movsd   c_075(%rip), %xmm13     # 0.75
    movsd   c_050(%rip), %xmm14     # 0.50
    xorpd   %xmm15, %xmm15          # 0.0

    .p2align 4
.Lloop:                             # here rax = 7*i
    /* ---- dp = |pres(i+1) - pres(i-1)| ---- */
    movsd   25(%rsi,%rax), %xmm0    # Q(i+1,PRES) = q[7i+25]
    subsd   11(%rsi,%rax), %xmm0    # - Q(i-1,PRES) = q[7i+11]
    movapd  %xmm0, %xmm3
    andpd   %xmm8, %xmm3            # xmm3 = |dp|  (kept for z)
    /* ---- dp2 = |pres(i+2) - pres(i-2)| ---- */
    movsd   32(%rsi,%rax), %xmm1    # Q(i+2,PRES) = q[7i+32]
    subsd   4(%rsi,%rax), %xmm1     # - Q(i-2,PRES) = q[7i+4]
    andpd   %xmm8, %xmm1            # xmm1 = |dp2|
    maxsd   %xmm10, %xmm1           # dp2 = max(dp2, 1e-99)
    /* ---- b = dp / dp2 ---- */
    movapd  %xmm3, %xmm4
    divsd   %xmm1, %xmm4            # xmm4 = b
    /* ---- a = (0.85 - b) / 0.10, clamped to [0,1] ---- */
    movapd  %xmm11, %xmm2           # 0.85
    subsd   %xmm4, %xmm2            # 0.85 - b
    divsd   %xmm12, %xmm2           # / 0.10
    minsd   %xmm9, %xmm2            # a = min(a, 1.0)
    maxsd   %xmm15, %xmm2           # a = max(a, 0.0)
    /* ---- z = |dp| / (gamc(i) * pres(i)) ---- */
    movsd   19(%rsi,%rax), %xmm5    # Q(i,GAMC) = q[7i+19]
    mulsd   18(%rsi,%rax), %xmm5    # * Q(i,PRES) = q[7i+18]
    divsd   %xmm5, %xmm3            # xmm3 = z
    /* ---- fz = (0.75 - z) / 0.50, upper clamp only ---- */
    movapd  %xmm13, %xmm6           # 0.75
    subsd   %xmm3, %xmm6            # 0.75 - z
    divsd   %xmm14, %xmm6           # / 0.50
    minsd   %xmm9, %xmm6            # fz = min(fz, 1.0)
    maxsd   %xmm6, %xmm2            # candidate f = max(a, fz)   (<= 1.0)
    /* ---- select: f = (velx(i+1) < velx(i)) ? candidate : 1.0 ---- */
    movsd   22(%rsi,%rax), %xmm0    # Q(i+1,VELX) = q[7i+22]
    movsd   15(%rsi,%rax), %xmm1    # Q(i,VELX)   = q[7i+15]
    cmppd   $17, %xmm1, %xmm0       # low lane all-ones iff velx(i+1) < velx(i)
    vblendvpd %xmm0, %xmm2, %xmm9, %xmm2   # f = mask ? candidate : 1.0
    /* ---- flat[i] = min(f, 1.0) ---- */
    minsd   %xmm9, %xmm2
    movsd   %xmm2, (%rdx)
    add     $8, %rdx                # next output element
    add     $7, %rax                # next cell base offset (7 doubles)
    dec     %rcx
    jnz     .Lloop

.Ldone:
    ret

    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .balign 16
abs_mask:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
c_one:      .double 1.0
c_tiny:     .double 1e-99           # 1e-99 lower bound for dp2
c_085:      .double 0.85
c_010:      .double 0.10
c_075:      .double 0.75
c_050:      .double 0.50
