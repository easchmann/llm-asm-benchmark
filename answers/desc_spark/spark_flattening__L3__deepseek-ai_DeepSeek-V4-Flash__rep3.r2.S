    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    xorl    %eax, %eax                      # i = 0

.Lloop:
    cmpq    %rdi, %rax
    jge     .Lend

    # Compute flattening for j = i-1
    leaq    -1(%rax), %r8
    movq    %rsi, %r9                       # save q
    movq    %rdx, %r10                      # save flat
    movq    %rdi, %r11                      # save n
    # compute for j = r8
    # We'll compute inline for each j to avoid call issues

    # For j = i-1:
    # d = |p[j+1] - p[j-1]|
    # cell k offset = (k+3)*7
    # p[j-1] = q[7*(j-1+3)+4] = q[7*(j+2)+4]
    # p[j+1] = q[7*(j+1+3)+4] = q[7*(j+4)+4]
    # p[j-2] = q[7*(j+2)+4] = q[7*(j+1)+4]
    # p[j+2] = q[7*(j+2+3)+4] = q[7*(j+5)+4]

    # First compute j-1 and j+1 indices
    leaq    2(%r8), %rcx                    # j+2 for p[j-1]
    leaq    4(%r8), %rdx                    # j+4 for p[j+1]
    leaq    1(%r8), %rsi                    # j+1 for p[j-2]
    leaq    5(%r8), %rdi                    # j+5 for p[j+2]

    # Convert to offsets: (k+3)*7
    # For k = j+2: (j+5)*7 = 7j+35
    # For k = j+4: (j+7)*7 = 7j+49
    # For k = j+1: (j+4)*7 = 7j+28
    # For k = j+5: (j+8)*7 = 7j+56

    # Compute 7j
    leaq    (%r8,%r8,2), %rbx               # 3j
    leaq    (%rbx,%r8,4), %rbx              # 7j

    # p[j-1] at (7j+35)*8 + q + 4*8
    leaq    35(%rbx), %r12
    leaq    4(%r12), %r12
    movsd   (%r9,%r12,8), %xmm0             # p[j-1]

    # p[j+1] at (7j+49)*8 + q + 4*8
    leaq    49(%rbx), %r12
    leaq    4(%r12), %r12
    movsd   (%r9,%r12,8), %xmm1             # p[j+1]

    # d = |p[j+1] - p[j-1]|
    subsd   %xmm0, %xmm1
    andpd   .Labs_mask(%rip), %xmm1         # d in xmm1

    # p[j-2] at (7j+28)*8 + q + 4*8
    leaq    28(%rbx), %r12
    leaq    4(%r12), %r12
    movsd   (%r9,%r12,8), %xmm2             # p[j-2]

    # p[j+2] at (7j+56)*8 + q + 4*8
    leaq    56(%rbx), %r12
    leaq    4(%r12), %r12
    movsd   (%r9,%r12,8), %xmm3             # p[j+2]

    # denom = |p[j+2] - p[j-2]|
    subsd   %xmm2, %xmm3
    andpd   .Labs_mask(%rip), %xmm3
    movsd   .Ltiny(%rip), %xmm4
    maxsd   %xmm4, %xmm3                    # max(denom, 1e-99)

    # beta = d / denom
    divsd   %xmm3, %xmm1                    # beta in xmm1
    movsd   %xmm1, %xmm13                   # save beta

    # z = d / (gamma * p[j])
    # p[j] at (7j+21)*8 + q + 4*8
    leaq    21(%rbx), %r12
    leaq    4(%r12), %r12
    movsd   (%r9,%r12,8), %xmm5             # p[j]

    # gamma[j] at (7j+21)*8 + q + 5*8
    leaq    21(%rbx), %r12
    leaq    5(%r12), %r12
    movsd   (%r9,%r12,8), %xmm6             # gamma

    mulsd   %xmm5, %xmm6                    # gamma * p[j]
    # d still in xmm1 (before we overwrite)
    movsd   %xmm1, %xmm7                    # d
    divsd   %xmm6, %xmm7                    # z in xmm7

    # Check vx[j+1] < vx[j-1]
    # vx[j-1] at (7j+35)*8 + q + 1*8
    leaq    35(%rbx), %r12
    leaq    1(%r12), %r12
    movsd   (%r9,%r12,8), %xmm8             # vx[j-1]

    # vx[j+1] at (7j+49)*8 + q + 1*8
    leaq    49(%rbx), %r12
    leaq    1(%r12), %r12
    movsd   (%r9,%r12,8), %xmm9             # vx[j+1]

    ucomisd %xmm8, %xmm9
    jae     .Lset_one_j_minus_1

    # Compute val1 = clamp((0.85 - beta)/0.10, 0, 1)
    movsd   .Lc085(%rip), %xmm10
    subsd   %xmm13, %xmm10                  # 0.85 - beta
    mulsd   .Lten(%rip), %xmm10             # * 10
    xorps   %xmm11, %xmm11
    maxsd   %xmm11, %xmm10                  # max(0, ...)
    movsd   .Lone(%rip), %xmm11
    minsd   %xmm11, %xmm10                  # min(1, ...)

    # Compute val2 = min((0.75 - z)/0.50, 1)
    movsd   .Lc075(%rip), %xmm11
    subsd   %xmm7, %xmm11                   # 0.75 - z
    addsd   %xmm11, %xmm11                  # * 2
    movsd   .Lone(%rip), %xmm12
    minsd   %xmm12, %xmm11                  # min(1, ...)

    # val = max(val1, val2)
    maxsd   %xmm11, %xmm10
    movsd   %xmm10, %xmm14                  # result for j=i-1
    jmp     .Ldone_j_minus_1

.Lset_one_j_minus_1:
    movsd   .Lone(%rip), %xmm14

.Ldone_j_minus_1:

    # Now compute for j = i
    movq    %rax, %r8
    # Recompute everything for j = i
    leaq    2(%r8), %rcx
    leaq    4(%r8), %rdx
    leaq    1(%r8), %rsi
    leaq    5(%r8), %rdi

    leaq    (%r8,%r8,2), %rbx
    leaq    (%rbx,%r8,4), %rbx

    # p[j-1] at (7j+35)
    leaq    35(%rbx), %r12
    leaq    4(%r12), %r12
    movsd   (%r9,%r12,8), %xmm0

    # p[j+1] at (7j+49)
    leaq    49(%rbx), %r12
    leaq    4(%r12), %r12
    movsd   (%r9,%r12,8), %xmm1

    subsd   %xmm0, %xmm1
    andpd   .Labs_mask(%rip), %xmm1

    # p[j-2] at (7j+28)
    leaq    28(%rbx), %r12
    leaq    4(%r12), %r12
    movsd   (%r9,%r12,8), %xmm2

    # p[j+2] at (7j+56)
    leaq    56(%rbx), %r12
    leaq    4(%r12), %r12
    movsd   (%r9,%r12,8), %xmm3

    subsd   %xmm2, %xmm3
    andpd   .Labs_mask(%rip), %xmm3
    movsd   .Ltiny(%rip), %xmm4
    maxsd   %xmm4, %xmm3
    divsd   %xmm3, %xmm1
    movsd   %xmm1, %xmm13

    # p[j] at (7j+21)
    leaq    21(%rbx), %r12
    leaq    4(%r12), %r12
    movsd   (%r9,%r12,8), %xmm5

    # gamma at (7j+21)+5
    leaq    21(%rbx), %r12
    leaq    5(%r12), %r12
    movsd   (%r9,%r12,8), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm1, %xmm7
    divsd   %xmm6, %xmm7

    # vx[j-1] at (7j+35)+1
    leaq    35(%rbx), %r12
    leaq    1(%r12), %r12
    movsd   (%r9,%r12,8), %xmm8

    # vx[j+1] at (7j+49)+1
    leaq    49(%rbx), %r12
    leaq    1(%r12), %r12
    movsd   (%r9,%r12,8), %xmm9

    ucomisd %xmm8, %xmm9
    jae     .Lset_one_j

    movsd   .Lc085(%rip), %xmm10
    subsd   %xmm13, %xmm10
    mulsd   .Lten(%rip), %xmm10
    xorps   %xmm11, %xmm11
    maxsd   %xmm11, %xmm10
    movsd   .Lone(%rip), %xmm11
    minsd   %xmm11, %xmm10

    movsd   .Lc075(%rip), %xmm11
    subsd   %xmm7, %xmm11
    addsd   %xmm11, %xmm11
    movsd   .Lone(%rip), %xmm12
    minsd   %xmm12, %xmm11

    maxsd   %xmm11, %xmm10
    movsd   %xmm10, %xmm15
    jmp     .Ldone_j

.Lset_one_j:
    movsd   .Lone(%rip), %xmm15

.Ldone_j:
    # min with previous
    minsd   %xmm14, %xmm15

    # Now compute for j = i+1
    leaq    1(%rax), %r8
    # Recompute for j = i+1
    leaq    2(%r8), %rcx
    leaq    4(%r8), %rdx
    leaq    1(%r8), %rsi
    leaq    5(%r8), %rdi

    leaq    (%r8,%r8,2), %rbx
    leaq    (%rbx,%r8,4), %rbx

    # p[j-1] at (7j+35)
    leaq    35(%rbx), %r12
    leaq    4(%r12), %r12
    movsd   (%r9,%r12,8), %xmm0

    # p[j+1] at (7j+49)
    leaq    49(%rbx), %r12
    leaq    4(%r12), %r12
    movsd   (%r9,%r12,8), %xmm1

    subsd   %xmm0, %xmm1
    andpd   .Labs_mask(%rip), %xmm1

    # p[j-2] at (7j+28)
    leaq    28(%rbx), %r12
    leaq    4(%r12), %r12
    movsd   (%r9,%r12,8), %xmm2

    # p[j+2] at (7j+56)
    leaq    56(%rbx), %r12
    leaq    4(%r12), %r12
    movsd   (%r9,%r12,8), %xmm3

    subsd   %xmm2, %xmm3
    andpd   .Labs_mask(%rip), %xmm3
    movsd   .Ltiny(%rip), %xmm4
    maxsd   %xmm4, %xmm3
    divsd   %xmm3, %xmm1
    movsd   %xmm1, %xmm13

    # p[j] at (7j+21)
    leaq    21(%rbx), %r12
    leaq    4(%r12), %r12
    movsd   (%r9,%r12,8), %xmm5

    # gamma at (7j+21)+5
    leaq    21(%rbx), %r12
    leaq    5(%r12), %r12
    movsd   (%r9,%r12,8), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm1, %xmm7
    divsd   %xmm6, %xmm7

    # vx[j-1] at (7j+35)+1
    leaq    35(%rbx), %r12
    leaq    1(%r12), %r12
    movsd   (%r9,%r12,8), %xmm8

    # vx[j+1] at (7j+49)+1
    leaq    49(%rbx), %r12
    leaq    1(%r12), %r12
    movsd   (%r9,%r12,8), %xmm9

    ucomisd %xmm8, %xmm9
    jae     .Lset_one_j_plus_1

    movsd   .Lc085(%rip), %xmm10
    subsd   %xmm13, %xmm10
    mulsd   .Lten(%rip), %xmm10
    xorps   %xmm11, %xmm11
    maxsd   %xmm11, %xmm10
    movsd   .Lone(%rip), %xmm11
    minsd   %xmm11, %xmm10

    movsd   .Lc075(%rip), %xmm11
    subsd   %xmm7, %xmm11
    addsd   %xmm11, %xmm11
    movsd   .Lone(%rip), %xmm12
    minsd   %xmm12, %xmm11

    maxsd   %xmm11, %xmm10
    movsd   %xmm10, %xmm14
    jmp     .Ldone_j_plus_1

.Lset_one_j_plus_1:
    movsd   .Lone(%rip), %xmm14

.Ldone_j_plus_1:
    minsd   %xmm14, %xmm15

    # Store flat[i] = xmm15
    movsd   %xmm15, (%r10,%rax,8)

    incq    %rax
    jmp     .Lloop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Labs_mask:
    .quad 0x7fffffffffffffff
.Ltiny:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lten:
    .double 10.0
.Lone:
    .double 1.0
    .text
    .size spark_flattening, .-spark_flattening
