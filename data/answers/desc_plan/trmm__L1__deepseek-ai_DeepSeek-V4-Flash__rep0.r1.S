    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    # System V: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n

    # Compute strides
    shlq    $3, %r12            # r12 = m*8  (row stride A in bytes)
    shlq    $3, %r13            # r13 = n*8  (row stride B in bytes)

    # Check if n < 4: use scalar path
    cmpq    $4, %rsi
    jl      .Lscalar_path

    # ---------- Vectorized path (n >= 4) ----------
    # Outer loop over i = 0 .. m-1
    xorq    %rbx, %rbx          # i = 0
.Louter_loop:
    cmpq    %rdi, %rbx          # i >= m ?
    jge     .Louter_done

    # Compute B_i_ptr = B + i*n*8 = rcx + i*r13
    movq    %rcx, %r8
    movq    %rbx, %rax
    imulq   %r13, %rax
    addq    %rax, %r8           # r8 = B + i*r13 = row i of B

    # Number of vector chunks: n/4
    movq    %rsi, %rax
    shrq    $2, %rax            # rax = n/4 (number of ymm chunks)
    movq    %rax, %r10          # save chunk count

    # Process each chunk (4 columns at a time)
    xorq    %r9, %r9            # chunk index c = 0
.Lchunk_loop:
    cmpq    %r10, %r9           # c >= n/4 ?
    jge     .Lchunk_done

    # Compute pointer to B_i + c*4
    movq    %r8, %r11           # r11 = B_i_ptr
    movq    %r9, %rax
    shlq    $5, %rax            # c*32 bytes
    addq    %rax, %r11          # r11 = &B[i][4c]

    # Initialize accumulator ymm1 = 0
    vxorpd  %ymm1, %ymm1, %ymm1

    # k-loop: k = i+1 .. m-1
    movq    %rbx, %rax
    incq    %rax                # k = i+1
.Lk_loop:
    cmpq    %rdi, %rax          # k >= m ?
    jge     .Lk_done

    # Load A[k][i] = A + (k*m + i)*8
    movq    %rax, %rbp          # save k
    imulq   %rdi, %rbp          # k*m
    addq    %rbx, %rbp          # k*m + i
    shlq    $3, %rbp            # *8
    movq    %rdx, %rsi_tmp
    # Use r14 as temporary (callee-saved, we'll save/restore later)
    # Actually we haven't saved r14, so let's use rbp for address computing
    # We'll use r15 as temp, but it's caller-saved, fine
    movq    %rdx, %r15
    addq    %rbp, %r15          # r15 = &A[k][i]
    vmovsd  (%r15), %xmm2       # xmm2 = A[k][i]

    # Load B[k][4c..4c+3] = B + k*r13 + 4c*8
    movq    %rcx, %r15
    movq    %rax, %rbp
    imulq   %r13, %rbp          # k*r13
    addq    %rbp, %r15
    movq    %r9, %rbp
    shlq    $5, %rbp            # 4c*8 = 32*c
    addq    %rbp, %r15          # r15 = &B[k][4c]
    vmovupd (%r15), %ymm3       # ymm3 = B[k][4c..4c+3]

    # ymm1 += A[k][i] * ymm3
    vbroadcastsd %xmm2, %ymm2
    vfmadd231pd %ymm2, %ymm3, %ymm1

    # k++
    incq    %rax
    jmp     .Lk_loop
.Lk_done:

    # Finalize: B[i][4c..4c+3] = alpha * (B[i][4c..4c+3] + acc)
    vmovupd (%r11), %ymm2       # ymm2 = B[i][4c..4c+3]
    vaddpd  %ymm1, %ymm2, %ymm2
    vbroadcastsd %xmm0, %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11)

    # next chunk
    incq    %r9
    jmp     .Lchunk_loop
.Lchunk_done:

    # Handle tail columns (n % 4) with scalar code
    movq    %rsi, %rax
    andq    $3, %rax            # rax = n%4
    jz      .Ltail_done

    # Compute base = n - (n%4)
    movq    %rsi, %rbp
    subq    %rax, %rbp          # base = n - (n%4)

    # For each tail column index jj = 0 .. (n%4 - 1)
    xorq    %r9, %r9            # tail index
.Ltail_loop:
    cmpq    %rax, %r9
    jge     .Ltail_done

    # column index j = base + r9
    movq    %rbp, %r10
    addq    %r9, %r10           # r10 = j

    # accumulator = 0.0 in xmm1
    vxorpd  %xmm1, %xmm1, %xmm1

    # k-loop: k = i+1 .. m-1
    movq    %rbx, %rcx_tmp
    # Actually we need k, so let's just use rax
    movq    %rbx, %rax
    incq    %rax                # k = i+1
.Ltail_k:
    cmpq    %rdi, %rax
    jge     .Ltail_k_done

    # A[k][i]
    movq    %rdx, %r15
    movq    %rax, %rbp
    imulq   %rdi, %rbp
    addq    %rbx, %rbp
    shlq    $3, %rbp
    addq    %rbp, %r15
    vmovsd  (%r15), %xmm2       # xmm2 = A[k][i]

    # B[k][j]
    movq    %rcx, %r15
    movq    %rax, %rbp
    imulq   %r13, %rbp          # k*r13
    addq    %rbp, %r15
    movq    %r10, %rbp
    shlq    $3, %rbp            # j*8
    addq    %rbp, %r15
    vmovsd  (%r15), %xmm3       # xmm3 = B[k][j]

    # acc += a*b
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    incq    %rax
    jmp     .Ltail_k
.Ltail_k_done:

    # B[i][j] = alpha * (B[i][j] + acc)
    # Compute &B[i][j]
    movq    %r8, %r15           # B_i_ptr
    movq    %r10, %rbp
    shlq    $3, %rbp
    addq    %rbp, %r15          # r15 = &B[i][j]
    vmovsd  (%r15), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r15)

    incq    %r9
    jmp     .Ltail_loop
.Ltail_done:

    incq    %rbx
    jmp     .Louter_loop
.Louter_done:
    jmp     .Lend

# ---------- Scalar path (n < 4) ----------
.Lscalar_path:
    # i loop
    xorq    %rbx, %rbx
.Lscalar_outer:
    cmpq    %rdi, %rbx
    jge     .Lscalar_outer_done

    # For each column j
    xorq    %rbp, %rbp          # j = 0
.Lscalar_j:
    cmpq    %rsi, %rbp
    jge     .Lscalar_j_done

    # acc = 0.0
    vxorpd  %xmm1, %xmm1, %xmm1

    # k = i+1
    movq    %rbx, %rax
    incq    %rax
.Lscalar_k:
    cmpq    %rdi, %rax
    jge     .Lscalar_k_done

    # a = A[k][i]
    movq    %rdx, %r8
    movq    %rax, %r9
    imulq   %rdi, %r9           # k*m
    addq    %rbx, %r9           # + i
    shlq    $3, %r9
    addq    %r9, %r8
    vmovsd  (%r8), %xmm2

    # b = B[k][j]
    movq    %rcx, %r8
    movq    %rax, %r9
    imulq   %r13, %r9           # k*n*8
    addq    %r9, %r8
    movq    %rbp, %r9
    shlq    $3, %r9
    addq    %r9, %r8
    vmovsd  (%r8), %xmm3

    # acc += a*b
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    incq    %rax
    jmp     .Lscalar_k
.Lscalar_k_done:

    # B[i][j] = alpha * (B[i][j] + acc)
    movq    %rcx, %r8
    movq    %rbx, %r9
    imulq   %r13, %r9
    addq    %r9, %r8
    movq    %rbp, %r9
    shlq    $3, %r9
    addq    %r9, %r8
    vmovsd  (%r8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8)

    incq    %rbp
    jmp     .Lscalar_j
.Lscalar_j_done:

    incq    %rbx
    jmp     .Lscalar_outer
.Lscalar_outer_done:

.Lend:
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size trmm, .-trmm
