# ni_flattening - flattening parameter computation (CASTRO/AMReX-style)
# void ni_flattening(long n, const double *q, double *flat)
#
# GNU assembler, AT&T syntax, x86-64 System V. Uses SSE2 only.

    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    mov     %rdi, %r9           # r9 = loop counter (n)
    mov     %rsi, %rcx          # rcx = q + 56*i bytes (i = 0)
    mov     %rdx, %r8           # r8 = output pointer

.Lloop:
    # ---- dp = Q(i+1,PRES) - Q(i-1,PRES); dp = |dp| ----
    # offsets from rcx (= q + 56*i bytes):
    #   Q(i+1,PRES) = 200 , Q(i-1,PRES) = 88
    movsd   200(%rcx), %xmm2
    subsd    88(%rcx), %xmm2
    pxor     %xmm3, %xmm3
    subsd    %xmm2, %xmm3        # xmm3 = -dp
    maxsd    %xmm3, %xmm2        # xmm2 = |dp|

    # ---- dp2 = Q(i+2,PRES) - Q(i-2,PRES); dp2 = |dp2| ----
    #   Q(i+2,PRES) = 256 , Q(i-2,PRES) = 32
    movsd   256(%rcx), %xmm4
    subsd    32(%rcx), %xmm4
    pxor     %xmm3, %xmm3
    subsd    %xmm4, %xmm3        # xmm3 = -dp2
    maxsd    %xmm3, %xmm4        # xmm4 = |dp2|

    # ---- dp2 = max(dp2, 1e-99) ----
    maxsd    .Le99(%rip), %xmm4

    # ---- b = dp / dp2 ----
    movsd    %xmm2, %xmm0
    divsd    %xmm4, %xmm0        # xmm0 = b

    # ---- z = dp / (GAMC(i) * PRES(i)) ----
    #   Q(i,GAMC) = 152 , Q(i,PRES) = 144
    movsd   152(%rcx), %xmm5
    mulsd   144(%rcx), %xmm5    # xmm5 = gamma * p  (> 0)
    movsd    %xmm2, %xmm3
    divsd    %xmm5, %xmm3        # xmm3 = z

    # ---- a = (0.85 - b) / 0.10, clamped to [0, 1] ----
    movsd   .Lg085(%rip), %xmm1
    subsd    %xmm0, %xmm1        # 0.85 - b
    divsd   .Lg010(%rip), %xmm1 # / 0.10
    minsd   .Lg1(%rip), %xmm1   # clamp upper to 1
    maxsd   .Lg0(%rip), %xmm1   # clamp lower to 0 ; xmm1 = a

    # ---- if (Q(i+1,VELX) < Q(i,VELX)) ----
    #   Q(i+1,VELX) = 176 , Q(i,VELX) = 120
    # comisd sets CF=1 when vel(i+1) < vel(i); fall through on CF=1.
    # jp handles unordered exactly like C (condition evaluated as false).
    movsd   176(%rcx), %xmm5
    comisd  120(%rcx), %xmm5
    jp      .Lelse              # unordered -> condition false
    jb      .Lfz                # vel(i+1) < vel(i) -> compute fz
    jmp     .Lelse              # greater or equal -> f = 1

    # ---- fz = (0.75 - z) / 0.50, clamped above by 1 only ----
.Lfz:
    movsd   .Lg075(%rip), %xmm4
    subsd    %xmm3, %xmm4        # 0.75 - z
    addsd    %xmm4, %xmm4        # * 2.0 == / 0.50 (exact)
    minsd   .Lg1(%rip), %xmm4   # fz = min(fz, 1)

    # ---- f = max(a, fz) ----
    maxsd    %xmm1, %xmm4        # f = max(fz, a)

    # ---- flat[i] = min(f, 1) ----
    minsd   .Lg1(%rip), %xmm4
    movsd    %xmm4, (%r8)
    jmp     .Lnext

.Lelse:
    movsd   .Lg1(%rip), %xmm4   # f = 1.0
    movsd    %xmm4, (%r8)

.Lnext:
    add     $56, %rcx           # advance one cell (7 doubles)
    add     $8,  %r8            # advance one output element
    dec     %r9
    jne     .Lloop
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .align 8
.Lg0:    .double 0.0
.Lg1:    .double 1.0
.Lg085:  .double 0.85
.Lg010:  .double 0.10
.Lg075:  .double 0.75
.Le99:   .double 1e-99
