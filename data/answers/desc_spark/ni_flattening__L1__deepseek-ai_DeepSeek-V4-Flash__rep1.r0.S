# -----------------------------------------------------------------------------
# void ni_flattening(long n, const double *q, double *flat)
# -----------------------------------------------------------------------------
    .text
    .globl  ni_flattening
    .type   ni_flattening, @function

ni_flattening:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    #   rdi = n  (long)
    #   rsi = q  (const double*)
    #   rdx = flat (double*)

    # If n <= 0, just return
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %rcx          # rcx = n (loop counter / index)

    # Precompute constants we'll use
    # 1e-99   -> in double: 0x036F000000000000 (approx)
    movsd   .Lconst_1e_99(%rip), %xmm15

    # We'll use xmm14 = 0.10
    movsd   .Lconst_010(%rip), %xmm14

    # xmm13 = 0.85
    movsd   .Lconst_085(%rip), %xmm13

    # xmm12 = 0.75
    movsd   .Lconst_075(%rip), %xmm12

    # xmm11 = 0.50
    movsd   .Lconst_050(%rip), %xmm11

    # xmm10 = 0.0
    xorpd   %xmm10, %xmm10

    # xmm9 = 1.0
    movsd   .Lconst_1_0(%rip), %xmm9

    # For each i = 0 .. n-1
    xorl    %r8d, %r8d          # r8 = i (0-based)
.Lloop:
    cmpq    %rcx, %r8
    jge     .Ldone

    # ------------------------------------------------------------------
    # Step 1: compute d1 = |p[i+1] - p[i-1]|  (p = q[7*(cell+2)+4])
    # Cell index for p is offset in doubles = 7*(cell+2)+4
    # So address of p[cell] = q + 8*(7*(cell+2)+4)

    # p[i-1] -> cell = i-1  => offset = 7*(i+1)+4 = 7*i+11
    # p[i+1] -> cell = i+1  => offset = 7*(i+3)+4 = 7*i+25

    mov     %r8, %rax
    imulq   $7, %rax, %rax      # rax = 7*i
    leaq    11(%rax), %r9       # r9  = 7*i+11  -> index for p[i-1]
    leaq    25(%rax), %r10      # r10 = 7*i+25  -> index for p[i+1]

    movsd   (%rsi,%r9,8), %xmm0   # p[i-1]
    movsd   (%rsi,%r10,8), %xmm1   # p[i+1]
    subsd   %xmm0, %xmm1           # p[i+1] - p[i-1]
    andpd   .Labs_mask(%rip), %xmm1 # d1 = | ... |
    movsd   %xmm1, %xmm6           # keep d1 in xmm6 (will reuse)

    # ------------------------------------------------------------------
    # Step 2: d2 = |p[i+2] - p[i-2]|
    # p[i-2] -> cell = i-2 => offset = 7*(i)+4 = 7*i+4
    # p[i+2] -> cell = i+2 => offset = 7*(i+4)+4 = 7*i+32
    leaq    4(%rax), %r11          # offset p[i-2]
    leaq    32(%rax), %r12         # offset p[i+2]

    movsd   (%rsi,%r11,8), %xmm0   # p[i-2]
    movsd   (%rsi,%r12,8), %xmm1   # p[i+2]
    subsd   %xmm0, %xmm1
    andpd   .Labs_mask(%rip), %xmm1 # d2 = | ... |

    # ------------------------------------------------------------------
    # Step 3: b = d1 / max(d2, 1e-99)
    maxsd   %xmm15, %xmm1          # d2 = max(d2, 1e-99)
    movsd   %xmm6, %xmm0           # d1
    divsd   %xmm1, %xmm0           # b = d1 / max(d2, 1e-99)
    movsd   %xmm0, %xmm5           # keep b in xmm5

    # ------------------------------------------------------------------
    # Step 4: z = d1 / (gamma[i] * p[i])
    # gamma[i] -> cell i => offset = 7*(i+2)+5 = 7*i+19
    leaq    19(%rax), %r13
    movsd   (%rsi,%r13,8), %xmm1   # gamma[i]
    # p[i] -> cell i => offset = 7*i+18
    leaq    18(%rax), %r14
    movsd   (%rsi,%r14,8), %xmm2   # p[i]
    mulsd   %xmm2, %xmm1           # gamma[i] * p[i]
    divsd   %xmm1, %xmm6           # z = d1 / (gamma[i]*p[i])
    movsd   %xmm6, %xmm4           # keep z in xmm4

    # ------------------------------------------------------------------
    # Step 5: a = max(0, min(1, (0.85 - b) / 0.10))
    movsd   %xmm13, %xmm0          # 0.85
    subsd   %xmm5, %xmm0           # 0.85 - b
    divsd   %xmm14, %xmm0          # (0.85 - b)/0.10

    # min(1, ..)
    minpd   ? Actually scalar: use minsd
    minsd   %xmm9, %xmm0           # min(1, result)
    maxsd   %xmm10, %xmm0          # max(0, ...)
    movsd   %xmm0, %xmm3           # a in xmm3

    # ------------------------------------------------------------------
    # Step 6: check u[i+1] < u[i]  (u = x-velocity => v=1)
    # u[i]   -> cell i   => offset 7*i+15
    # u[i+1] -> cell i+1 => offset 7*i+22
    leaq    15(%rax), %r15
    movsd   (%rsi,%r15,8), %xmm0   # u[i]
    leaq    22(%rax), %rbx
    movsd   (%rsi,%rbx,8), %xmm1   # u[i+1]
    comisd  %xmm0, %xmm1           # compares u[i+1] with u[i]; will set CF if u[i+1]<u[i]
    jae     .Lskip_ucheck          # if not less, skip

    # ------------------------------------------------------------------
    # Step 7: f = max(a, min(1, (0.75 - z) / 0.50))
    movsd   %xmm12, %xmm0          # 0.75
    subsd   %xmm4, %xmm0           # 0.75 - z
    divsd   %xmm11, %xmm0          # /0.50

    minsd   %xmm9, %xmm0           # min(1, result)
    maxsd   %xmm3, %xmm0           # max(a, ...)
    movsd   %xmm0, %xmm2           # f in xmm2

    jmp     .Lstore

.Lskip_ucheck:
    movsd   %xmm9, %xmm2           # f = 1

.Lstore:
    # flat[i] = min(1, f)
    minsd   %xmm9, %xmm2
    movsd   %xmm2, (%rdx,%r8,8)    # flat[i] = result

    # loop increment
    incq    %r8
    jmp     .Lloop

.Ldone:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    # ---------- constants ----------
    .section .rodata
    .align 8
.Lconst_1e_99:
    .quad 0x036F000000000000      # ~1e-99
.Lconst_010:
    .quad 0x3FB999999999999A      # 0.10
.Lconst_085:
    .quad 0x3FE999999999999A      # 0.85 (approx)
.Lconst_075:
    .quad 0x3FE8000000000000      # 0.75
.Lconst_050:
    .quad 0x3FE0000000000000      # 0.50
.Lconst_1_0:
    .quad 0x3FF0000000000000      # 1.0
.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF, 0   # double 0x7FF... for abs (only low 64 bits used)

    .size ni_flattening, .-ni_flattening
