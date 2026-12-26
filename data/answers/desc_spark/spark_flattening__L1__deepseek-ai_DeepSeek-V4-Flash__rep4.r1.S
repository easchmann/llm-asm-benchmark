    .text
    .globl spark_flattening
    .type spark_flattening, @function

# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
spark_flattening:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    xorl    %r8d, %r8d                # i = 0

.Lloop_i:
    cmpq    %rdi, %r8
    jge     .Ldone

    movq    %r8, %r9                  # will use r9 for inner loop j
    movsd   .Lone(%rip), %xmm15       # m = 1.0

    # ---- loop over j = i-1, i, i+1 ----
    leaq    -1(%r8), %r10             # j_start = i-1
    leaq    2(%r8), %r11              # j_end = i+2 (exclusive)
.Lloop_j:
    cmpq    %r11, %r10
    jge     .Lstore

    # compute q pointers for j-2, j-1, j, j+1, j+2
    # q index: (j-2)*7 ; pointer = q + (j-2)*7*8
    leaq    -2(%r10), %rax
    imulq   $56, %rax, %rax           # 7 * 8 = 56 bytes per cell
    addq    %rsi, %rax                # rax = &q[j-2][0]

    # Load values we need:
    # q[j-2]: p, gamma, u
    movsd   32(%rax), %xmm0           # p[j-2]
    movsd   40(%rax), %xmm1           # gamma[j-2]
    movsd   8(%rax),  %xmm2           # u[j-2]

    # q[j-1]
    leaq    56(%rax), %rbx            # &q[j-1][0]
    movsd   32(%rbx), %xmm3           # p[j-1]
    movsd   40(%rbx), %xmm4           # gamma[j-1]
    movsd   8(%rbx),  %xmm5           # u[j-1]

    # q[j]
    leaq    56(%rbx), %rcx            # &q[j][0]
    movsd   32(%rcx), %xmm6           # p[j]
    movsd   40(%rcx), %xmm7           # gamma[j]
    movsd   8(%rcx),  %xmm8           # u[j]

    # q[j+1]
    leaq    56(%rcx), %rdx_tmp        # &q[j+1][0]
    movsd   32(%rdx_tmp), %xmm9       # p[j+1]
    movsd   40(%rdx_tmp), %xmm10      # gamma[j+1]
    movsd   8(%rdx_tmp),  %xmm11      # u[j+1]

    # q[j+2]
    leaq    56(%rdx_tmp), %rsi_tmp    # &q[j+2][0]
    movsd   32(%rsi_tmp), %xmm12      # p[j+2]
    movsd   40(%rsi_tmp), %xmm13      # gamma[j+2]
    movsd   8(%rsi_tmp),  %xmm14      # u[j+2]

    # --- compute d1 = |p[j+1] - p[j-1]| ---
    movsd   %xmm9, %xmm0
    subsd   %xmm3, %xmm0              # p[j+1] - p[j-1]
    andpd   .Labsmask(%rip), %xmm0    # |...|
    movsd   %xmm0, %xmm1              # d1

    # --- compute d2 = |p[j+2] - p[j-2]| ---
    movsd   %xmm12, %xmm0
    subsd   %xmm?  # we need p[j-2] which we still have in xmm0 from earlier? 
    # Actually we saved p[j-2] in xmm0, but we overwrote. Need to reload.
    movsd   32(%rax), %xmm0           # p[j-2]   (rax still points to &q[j-2][0])
    movsd   %xmm12, %xmm2
    subsd   %xmm0, %xmm2              # p[j+2] - p[j-2]
    andpd   .Labsmask(%rip), %xmm2    # |...|
    movsd   %xmm2, %xmm3              # d2

    # beta = d1 / max(d2, 1e-99)
    movsd   .L1e99(%rip), %xmm4
    maxsd   %xmm4, %xmm3              # max(d2, 1e-99)
    movsd   %xmm1, %xmm5
    divsd   %xmm3, %xmm5              # beta

    # z = d1 / (gamma[j] * p[j])
    movsd   %xmm7, %xmm6              # gamma[j]
    mulsd   %xmm6, %xmm6              # gamma[j] * gamma[j] (wrong – need p[j])
    # Actually: gamma[j] * p[j]
    movsd   %xmm7, %xmm6
    mulsd   %xmm6, %xmm6              # wrong again; let's do this properly below.

    # We need to be careful. Let's recompute z cleanly:
    movsd   %xmm7, %xmm6              # gamma[j]
    mulsd   %xmm6, %xmm6              # oops. Use a different register.
    # Use xmm8 for temp? But xmm8 holds u[j] which we may still need.
    # Better: reload p[j] and gamma[j] from rcx.
    movsd   32(%rcx), %xmm6           # p[j]
    movsd   40(%rcx), %xmm7           # gamma[j]
    mulsd   %xmm7, %xmm6              # gamma[j] * p[j]
    movsd   %xmm1, %xmm8              # d1
    divsd   %xmm6, %xmm8              # z = d1 / (gamma[j]*p[j])

    # f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
    movsd   .Lc85(%rip), %xmm9
    movsd   .Lc75(%rip), %xmm10
    movsd   %xmm9, %xmm11
    subsd   %xmm5, %xmm11             # 0.85 - beta
    movsd   %xmm9, %xmm12
    subsd   %xmm10, %xmm12            # 0.85 - 0.75 = 0.10
    divsd   %xmm12, %xmm11            # (0.85-beta)/0.10
    movsd   .Lone(%rip), %xmm13
    minsd   %xmm13, %xmm11            # min(1, ...)
    xorpd   %xmm14, %xmm14            # 0.0
    maxsd   %xmm14, %xmm11            # max(0, ...)

    # if u[j+1] < u[j-1] then apply second condition
    movsd   8(%rdx_tmp), %xmm?        # reload u[j+1] (but we have it in xmm11 overwritten)
    # We need to compare u[j+1] and u[j-1]. Save them earlier.
    # Let's reload from memory:
    movsd   8(%rdx_tmp), %xmm0        # u[j+1]
    movsd   8(%rbx), %xmm1            # u[j-1]
    comisd  %xmm1, %xmm0
    jae     .Lset_f_one               # if u[j+1] >= u[j-1] → f=1

    # u[j+1] < u[j-1]: f = max(f, min(1, (0.75 - z)/(0.75 - 0.25)))
    movsd   %xmm10, %xmm0             # 0.75
    subsd   %xmm8, %xmm0              # 0.75 - z
    movsd   %xmm10, %xmm1
    subsd   .Lc25(%rip), %xmm1        # 0.75 - 0.25 = 0.50
    divsd   %xmm1, %xmm0              # (0.75-z)/0.50
    minsd   .Lone(%rip), %xmm0        # min(1, ...)
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0              # max(0, ...)
    maxsd   %xmm0, %xmm11             # f = max(f, ...)
    jmp     .Lapply_f

.Lset_f_one:
    movsd   .Lone(%rip), %xmm11       # f = 1

.Lapply_f:
    # m = min(m, f)
    minsd   %xmm11, %xmm15

    # next j
    incq    %r10
    jmp     .Lloop_j

.Lstore:
    # flat[i] = m
    movsd   %xmm15, (%rdx,%r8,8)
    incq    %r8
    jmp     .Lloop_i

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0
.Lone:
    .double 1.0
.L1e99:
    .double 1e-99
.Lc85:
    .double 0.85
.Lc75:
    .double 0.75
.Lc25:
    .double 0.25

.size spark_flattening, .-spark_flattening
