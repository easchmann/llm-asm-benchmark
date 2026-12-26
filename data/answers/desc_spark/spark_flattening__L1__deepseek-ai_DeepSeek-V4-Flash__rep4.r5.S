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

    movsd   .Lone(%rip), %xmm15       # m = 1.0

    # ---- loop over j = i-1, i, i+1 ----
    leaq    -1(%r8), %r10             # j_start = i-1
    leaq    2(%r8), %r11              # j_end = i+2 (exclusive)
.Lloop_j:
    cmpq    %r11, %r10
    jge     .Lstore

    # compute q pointer for j-2: q + (j-2)*7*8
    leaq    -2(%r10), %rax
    imulq   $56, %rax, %rax           # 7 doubles = 56 bytes per cell
    addq    %rsi, %rax                # rax = &q[j-2][0]

    # --- Load p values for j-2, j-1, j, j+1, j+2 ---
    movsd   32(%rax), %xmm0           # p[j-2]
    movsd   32+56(%rax), %xmm1        # p[j-1]
    movsd   32+112(%rax), %xmm2       # p[j]
    movsd   32+168(%rax), %xmm3       # p[j+1]
    movsd   32+224(%rax), %xmm4       # p[j+2]

    # --- d1 = |p[j+1] - p[j-1]| ---
    movsd   %xmm3, %xmm5
    subsd   %xmm1, %xmm5
    andpd   .Labsmask(%rip), %xmm5    # |d1|

    # --- d2 = |p[j+2] - p[j-2]| ---
    movsd   %xmm4, %xmm6
    subsd   %xmm0, %xmm6
    andpd   .Labsmask(%rip), %xmm6    # |d2|

    # --- beta = d1 / max(d2, 1e-99) ---
    movsd   .L1e99(%rip), %xmm7
    maxsd   %xmm7, %xmm6              # max(d2, 1e-99)
    movsd   %xmm5, %xmm8
    divsd   %xmm6, %xmm8              # beta

    # --- z = d1 / (gamma[j] * p[j]) ---
    movsd   40+112(%rax), %xmm9       # gamma[j]
    mulsd   %xmm2, %xmm9              # gamma[j] * p[j]
    movsd   %xmm5, %xmm10
    divsd   %xmm9, %xmm10             # z

    # --- f = max(0, min(1, (0.85 - beta) / 0.10)) ---
    movsd   .Lc85(%rip), %xmm11
    subsd   %xmm8, %xmm11             # 0.85 - beta
    movsd   .Lc10(%rip), %xmm12
    divsd   %xmm12, %xmm11            # (0.85-beta)/0.10
    movsd   .Lone(%rip), %xmm13
    minsd   %xmm13, %xmm11            # min(1, ...)
    xorpd   %xmm14, %xmm14
    maxsd   %xmm14, %xmm11            # f = max(0, ...)

    # --- if u[j+1] < u[j-1] then apply second condition ---
    movsd   8+168(%rax), %xmm0        # u[j+1]
    movsd   8+56(%rax), %xmm1         # u[j-1]
    comisd  %xmm1, %xmm0
    jae     .Lset_f_one               # if u[j+1] >= u[j-1], f=1

    # u[j+1] < u[j-1]
    movsd   .Lc75(%rip), %xmm0
    subsd   %xmm10, %xmm0             # 0.75 - z
    movsd   .Lc50(%rip), %xmm1
    divsd   %xmm1, %xmm0              # (0.75-z)/0.50
    minsd   %xmm13, %xmm0             # min(1, ...)
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0              # max(0, ...)
    maxsd   %xmm0, %xmm11             # f = max(f, ...)
    jmp     .Lapply_f

.Lset_f_one:
    movsd   .Lone(%rip), %xmm11       # f = 1

.Lapply_f:
    minsd   %xmm11, %xmm15            # m = min(m, f)

    incq    %r10
    jmp     .Lloop_j

.Lstore:
    movsd   %xmm15, (%rdx,%r8,8)      # flat[i] = m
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
    .quad 0x7fffffffffffffff
    .quad 0
.Lone:
    .double 1.0
.L1e99:
    .double 1e-99
.Lc85:
    .double 0.85
.Lc75:
    .double 0.75
.Lc50:
    .double 0.50
.Lc10:
    .double 0.10

.size spark_flattening, .-spark_flattening
