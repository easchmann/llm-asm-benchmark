# spark_shockdetect(long n, const double *q, double tiny, long *shock)
#   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
#
# Computes c[j] = sqrt(gamma[j]*p[j]/max(rho[j],tiny)) for cells j = -1..n
# into a local stack buffer (n+2 entries), then for each cell i = 0..n-1:
#   pmin = min(p[i-1],p[i],p[i+1]);  cmin = min(c[i-1],c[i],c[i+1])
#   div  = 0.5*(u[i+1]-u[i-1]);      grad = |0.5*(p[i+1]-p[i-1])|
#   shock[i] = (grad >= 0.5*pmin) && (-(0.1*cmin) >= div)
#
# GNU assembler, AT&T syntax, System V x86-64. Leaf function, no calls.

    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
spark_shockdetect:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                    # keep 16-byte alignment here

    mov     %rdi, %r12                  # r12 = n
    mov     %rsi, %r13                  # r13 = q
    mov     %rdx, %r14                  # r14 = shock

    # ---- allocate local buffer: c[0..n+1] (n+2 doubles), rounded to 16 ----
    lea     2(%r12), %rax
    shl     $3, %rax
    add     $15, %rax
    and     $-16, %rax
    sub     %rax, %rsp
    mov     %rsp, %r10                  # r10 = c buffer base

    # ---- pass 1: c[k] = sqrt(gamma*p / max(rho,tiny)), k = 0..n+1 ----
    #       (k = j+1 for cells j = -1..n; cell k base is q + 56*k)
    mov     %rsp, %r15                  # r15 = write pointer
    mov     %r12, %rax
    add     $2, %rax
    imul    $56, %rax, %rax
    add     %r13, %rax                  # rax = end = q + 56*(n+2)
    mov     %r13, %rcx                  # rcx = walk pointer (cell -1 base)
.Lc_loop:
    movsd   (%rcx), %xmm1               # rho
    movsd   32(%rcx), %xmm2             # p
    movsd   40(%rcx), %xmm3             # gamma
    maxsd   %xmm0, %xmm1                # max(rho, tiny)
    mulsd   %xmm2, %xmm3                # gamma*p
    divsd   %xmm1, %xmm3                # /max(rho,tiny)
    sqrtsd  %xmm3, %xmm3
    movsd   %xmm3, (%r15)
    add     $8, %r15
    add     $56, %rcx
    cmp     %rax, %rcx
    jb      .Lc_loop

    # ---- load floating constants ----
    movsd   .Lhalf(%rip), %xmm0         # 0.5
    movsd   .Lneg01(%rip), %xmm1        # -0.1
    movdqa  .Labsmask(%rip), %xmm2      # |x| mask

    # ---- pass 2: main loop over cells i = 0..n-1 ----
    mov     %r10, %r15                  # r15 = &c[i-1]  (c buffer index i)
    mov     %r12, %r9                   # r9 = loop counter
    mov     %r14, %rbx                  # rbx = &shock[i]
    lea     56(%r13), %r8               # r8 = &q[7*(i+1)]  (cell i base)
.Lloop2:
    movsd   88(%r8), %xmm5              # p[i+1]   (cell i+1 base +32)
    movsd   -24(%r8), %xmm3             # p[i-1]   (cell i-1 base +32)
    movsd   32(%r8), %xmm4              # p[i]
    movsd   -48(%r8), %xmm6             # u[i-1]   (cell i-1 base +8)
    movsd   64(%r8), %xmm7              # u[i+1]   (cell i+1 base +8)

    # grad = |0.5*(p[i+1] - p[i-1])|
    movaps  %xmm5, %xmm10
    subsd   %xmm3, %xmm10
    mulsd   %xmm0, %xmm10
    andpd   %xmm2, %xmm10               # xmm10 = grad

    # div = 0.5*(u[i+1] - u[i-1])
    subsd   %xmm6, %xmm7
    mulsd   %xmm0, %xmm7                # xmm7 = div

    # 0.5 * pmin
    minsd   %xmm4, %xmm3
    minsd   %xmm5, %xmm3
    mulsd   %xmm0, %xmm3                # xmm3 = 0.5*pmin

    # -(0.1 * cmin),  cmin = min(c[i-1], c[i], c[i+1])
    movsd   (%r15), %xmm8               # c[i-1] = buf[i]
    movsd   8(%r15), %xmm9              # c[i]   = buf[i+1]
    minsd   %xmm9, %xmm8
    movsd   16(%r15), %xmm9             # c[i+1] = buf[i+2]
    minsd   %xmm9, %xmm8
    mulsd   %xmm1, %xmm8                # xmm8 = -(0.1*cmin)

    # grad >= 0.5*pmin ?
    comisd  %xmm3, %xmm10
    jb      .Lzero
    # -(0.1*cmin) >= div ?
    comisd  %xmm7, %xmm8
    jb      .Lzero
    movq    $1, (%rbx)
    jmp     .Lnext2
.Lzero:
    movq    $0, (%rbx)
.Lnext2:
    add     $56, %r8
    add     $8, %r15
    add     $8, %rbx
    dec     %r9
    jnz     .Lloop2

    # ---- epilogue ----
    mov     %rbp, %rsp                  # discard local buffer
    sub     $40, %rsp                   # back down to the 5 saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Lhalf:     .quad 0x3FE0000000000000    # 0.5
.Lneg01:    .quad 0xBFB999999999999A    # -0.1
.Labsmask:  .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
