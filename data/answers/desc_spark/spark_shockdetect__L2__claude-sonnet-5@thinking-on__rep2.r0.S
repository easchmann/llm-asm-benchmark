/* x86-64 SysV implementation of:
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * q cell layout (7 doubles per cell): density, vx, vy, vz, pressure, gamma, eint
 * cell i address = q + 56*(i+1) bytes  (base for i = -1 is q itself)
 */

.section .rodata
.align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
half_const:
    .double 0.5
tenth_const:
    .double 0.1

.text
.globl spark_shockdetect
.type spark_shockdetect,@function
spark_shockdetect:
    # rdi = n, rsi = q, xmm0 = tiny, rdx = shock
    movapd  %xmm0, %xmm15          # keep tiny around

    mov     %rsi, %r8              # r8 -> cell(i-1); for i=0 that's cell(-1) == q
    mov     %rdx, %r9              # r9 -> &shock[i]

.Lloop:
    # ---- sound speed of cell (i-1) ----
    movsd   0(%r8), %xmm9
    maxsd   %xmm15, %xmm9
    movsd   40(%r8), %xmm4
    mulsd   32(%r8), %xmm4
    divsd   %xmm9, %xmm4
    sqrtsd  %xmm4, %xmm4           # c_im1

    # ---- sound speed of cell (i) ----
    movsd   56(%r8), %xmm9
    maxsd   %xmm15, %xmm9
    movsd   96(%r8), %xmm5
    mulsd   88(%r8), %xmm5
    divsd   %xmm9, %xmm5
    sqrtsd  %xmm5, %xmm5           # c_i

    # ---- sound speed of cell (i+1) ----
    movsd   112(%r8), %xmm9
    maxsd   %xmm15, %xmm9
    movsd   152(%r8), %xmm6
    mulsd   144(%r8), %xmm6
    divsd   %xmm9, %xmm6
    sqrtsd  %xmm6, %xmm6           # c_ip1

    movsd   32(%r8), %xmm0         # p_im1
    movsd   88(%r8), %xmm1         # p_i
    movsd   144(%r8), %xmm2        # p_ip1

    movsd   8(%r8), %xmm7          # u_im1
    movsd   120(%r8), %xmm8        # u_ip1

    # p_min = min(p_im1,p_i,p_ip1)
    movapd  %xmm0, %xmm9
    minsd   %xmm1, %xmm9
    minsd   %xmm2, %xmm9

    # c_min = min(c_im1,c_i,c_ip1)
    movapd  %xmm4, %xmm10
    minsd   %xmm5, %xmm10
    minsd   %xmm6, %xmm10

    # D = 0.5*(u_ip1 - u_im1)
    movapd  %xmm8, %xmm11
    subsd   %xmm7, %xmm11
    mulsd   half_const(%rip), %xmm11

    # G = |0.5*(p_ip1 - p_im1)|
    movapd  %xmm2, %xmm12
    subsd   %xmm0, %xmm12
    mulsd   half_const(%rip), %xmm12
    andpd   abs_mask(%rip), %xmm12

    # rhs1 = 0.5 * p_min ; cond1 = (G >= rhs1)
    movapd  %xmm9, %xmm13
    mulsd   half_const(%rip), %xmm13
    comisd  %xmm13, %xmm12
    setae   %al

    # rhs2 = 0.1 * c_min ; cond2 = (D + rhs2 <= 0)
    movapd  %xmm10, %xmm14
    mulsd   tenth_const(%rip), %xmm14
    addsd   %xmm14, %xmm11

    pxor    %xmm9, %xmm9
    comisd  %xmm9, %xmm11
    setbe   %cl

    and     %cl, %al
    movzbq  %al, %rax
    mov     %rax, (%r9)

    add     $56, %r8
    add     $8, %r9
    dec     %rdi
    jnz     .Lloop

    ret
.size spark_shockdetect, .-spark_shockdetect
