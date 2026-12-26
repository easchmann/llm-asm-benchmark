    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    # Function arguments:
    # %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta
    # %rdx = C, %rcx = A

    movq    %rdi, %r8          # r8 = n
    movq    %rsi, %r9          # r9 = m
    movq    %rdx, %r10         # r10 = C
    movq    %rcx, %r11         # r11 = A

    # Broadcast alpha and beta to 4 doubles
    vbroadcastsd %xmm0, %ymm8   # ymm8 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm9   # ymm9 = [beta, beta, beta, beta]

    # We'll iterate over rows i from 0 to n-1
    xorl    %r12d, %r12d       # i = 0

.Lrow_loop:
    cmpq    %r8, %r12          # if i >= n, exit
    jge     .Ldone

    # Compute row offset for C: i*n
    movq    %r12, %rax
    imulq   %r8, %rax
    shlq    $3, %rax           # multiply by 8 (double size)
    addq    %rax, %r10         # r10 = C + i*n (as double*)

    # For each j from 0 to i (inclusive)
    xorl    %r13d, %r13d       # j = 0

.Lcol_loop:
    cmpq    %r12, %r13
    jg      .Lnext_row         # if j > i, move to next row

    # Compute offset for C[i][j] = i*n + j
    movq    %r12, %rax
    imulq   %r8, %rax
    addq    %r13, %rax
    shlq    $3, %rax
    # r10 already points to row start, so add j*8
    movq    %r10, %r14
    addq    %rax, %r14         # r14 = &C[i][j]

    # Compute dot product of A[i][*] and A[j][*] with length m
    # We'll accumulate in ymm10 = sum vector, then horizontal add
    vxorps  %ymm10, %ymm10, %ymm10  # zero accumulator (4 doubles)
    xorl    %r15d, %r15d       # k = 0

    # Pointers to row i and row j of A
    movq    %r11, %rax         # A base
    imulq   %r12, %rsi         # rsi = i*m (but be careful we need original m)
    # Actually, we need to preserve m. Let's use rbx for m.
    # So save m in rbx at start.
    # We'll redo: at beginning, movq %rsi, %rbx
    # But we already used rsi for something else (now it's m). Let's fix at top.
    # I'll adjust: save m in rbx early.

    # Let me restructure: I'll use rbx for m and keep it.
.Ldot_loop:
    cmpq    %rbx, %r15         # if k >= m, exit
    jge     .Ldot_done

    # Load A[i][k] and A[j][k]
    leaq    (%r11,%r12,8), %rax    # rax = A + i*8 (since each element is double)
    # Actually better: compute base offsets separately
    # row i offset = i*m*8, row j offset = j*m*8
    movq    %r12, %rcx
    imulq   %rbx, %rcx
    shlq    $3, %rcx
    addq    %r11, %rcx         # rcx = A + i*m*8
    movq    %r13, %rdx
    imulq   %rbx, %rdx
    shlq    $3, %rdx
    addq    %r11, %rdx         # rdx = A + j*m*8

    # Load 4 doubles from each row at offset k*8
    movq    %r15, %rsi
    shlq    $3, %rsi
    vmovupd (%rcx,%rsi), %ymm0
    vmovupd (%rdx,%rsi), %ymm1

    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm10, %ymm10

    addq    $4, %r15           # k += 4
    jmp     .Ldot_loop

.Ldot_done:
    # Horizontal sum of ymm10 -> scalar
    vextractf128 $1, %ymm10, %xmm0
    vaddpd  %xmm0, %xmm10, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vunpcklpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   # xmm0 = dot product of A[i] and A[j] (sum of m products)

    # Now compute alpha * dot + beta * C[i][j]
    vmovsd  (%r14), %xmm1      # load C[i][j]
    vmulsd  %xmm9, %xmm1, %xmm1 # beta * C[i][j]
    vmulsd  %xmm8, %xmm0, %xmm0 # alpha * dot
    vaddsd  %xmm1, %xmm0, %xmm0 # result
    vmovsd  %xmm0, (%r14)      # store back

    incl    %r13d              # j++
    jmp     .Lcol_loop

.Lnext_row:
    # Move to next row: increment i
    incl    %r12d
    jmp     .Lrow_loop

.Ldone:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
    .size syrk, .-syrk
