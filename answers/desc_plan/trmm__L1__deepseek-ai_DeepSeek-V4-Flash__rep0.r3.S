    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # System V: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A base
    movq    %rcx, %r15          # r15 = B base

    # Compute strides
    movq    %r12, %rax
    shlq    $3, %rax            # m*8
    movq    %rax, %r8           # r8 = row stride A in bytes
    movq    %r13, %rax
    shlq    $3, %rax            # n*8
    movq    %rax, %r9           # r9 = row stride B in bytes

    # Check if n < 4: use scalar path
    cmpq    $4, %r13
    jl      .Lscalar_path

    # ---------- Vectorized path (n >= 4) ----------
    # Outer loop over i = 0 .. m-1
    xorl    %ebx, %ebx          # i = 0
.Louter_loop:
    cmpq    %r12, %rbx          # i >= m ?
    jge     .Louter_done

    # Process each chunk of 4 columns
    movq    %r13, %rax
    shrq    $2, %rax            # number of 4-column chunks
    movq    %rax, %r10          # chunk count

    xorl    %ebp, %ebp          # chunk index = 0
.Lchunk_loop:
    cmpq    %r10, %rbp          # chunk >= num_chunks ?
    jge     .Lchunk_done

    # Compute B[i][4*chunk] address
    movq    %r15, %rdi          # B base
    movq    %rbx, %rax
    imulq   %r9, %rax           # i * stride_B
    addq    %rax, %rdi
    movq    %rbp, %rax
    shlq    $5, %rax            # chunk * 32 bytes (4 doubles * 8)
    addq    %rax, %rdi          # rdi = &B[i][4*chunk]

    # Initialize accumulator = 0
    vxorpd  %ymm1, %ymm1, %ymm1

    # k-loop: k = i+1 to m-1
    movq    %rbx, %r11
    incq    %r11                # k = i+1
.Lk_loop:
    cmpq    %r12, %r11          # k >= m ?
    jge     .Lk_done

    # Load A[k][i]
    movq    %r14, %rax          # A base
    movq    %r11, %rcx
    imulq   %r12, %rcx          # k*m
    addq    %rbx, %rcx          # k*m + i
    shlq    $3, %rcx            # *8
    addq    %rcx, %rax          # &A[k][i]
    vmovsd  (%rax), %xmm2       # a = A[k][i]

    # Load B[k][4*chunk..4*chunk+3]
    movq    %r15, %rax          # B base
    movq    %r11, %rcx
    imulq   %r9, %rcx           # k * stride_B
    addq    %rcx, %rax
    movq    %rbp, %rcx
    shlq    $5, %rcx            # chunk * 32
    addq    %rcx, %rax          # &B[k][4*chunk]
    vmovupd (%rax), %ymm3       # row segment

    # acc += a * row_segment
    vbroadcastsd %xmm2, %ymm2
    vfmadd231pd %ymm2, %ymm3, %ymm1

    incq    %r11
    jmp     .Lk_loop
.Lk_done:

    # Finalize: B[i][chunk] = alpha * (B[i][chunk] + acc)
    vmovupd (%rdi), %ymm2       # original B[i][chunk]
    vaddpd  %ymm1, %ymm2, %ymm2
    vbroadcastsd %xmm0, %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)

    incq    %rbp
    jmp     .Lchunk_loop
.Lchunk_done:

    # Handle tail columns (n % 4)
    movq    %r13, %rax
    andq    $3, %rax            # n % 4
    jz      .Ltail_done

    # Process tail columns one at a time
    movq    %r13, %rcx
    subq    %rax, %rcx          # base = n - (n%4)
    movl    %ecx, %r10d         # tail_base

    xorl    %ebp, %ebp          # tail offset
.Ltail_loop:
    cmpq    %rax, %rbp
    jge     .Ltail_done

    # column j = tail_base + tail_offset
    movq    %r10, %r11
    addq    %rbp, %r11          # j

    # Initialize scalar accumulator
    vxorpd  %xmm1, %xmm1, %xmm1

    # k-loop
    movq    %rbx, %rcx
    incq    %rcx                # k = i+1
.Ltail_k:
    cmpq    %r12, %rcx
    jge     .Ltail_k_done

    # A[k][i]
    movq    %r14, %rax
    movq    %rcx, %rdx
    imulq   %r12, %rdx          # k*m
    addq    %rbx, %rdx          # + i
    shlq    $3, %rdx
    addq    %rdx, %rax
    vmovsd  (%rax), %xmm2       # a

    # B[k][j]
    movq    %r15, %rax
    movq    %rcx, %rdx
    imulq   %r9, %rdx           # k*stride_B
    addq    %rdx, %rax
    movq    %r11, %rdx
    shlq    $3, %rdx
    addq    %rdx, %rax
    vmovsd  (%rax), %xmm3       # b

    # acc += a*b
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    incq    %rcx
    jmp     .Ltail_k
.Ltail_k_done:

    # B[i][j] = alpha * (B[i][j] + acc)
    movq    %r15, %rax
    movq    %rbx, %rdx
    imulq   %r9, %rdx
    addq    %rdx, %rax
    movq    %r11, %rdx
    shlq    $3, %rdx
    addq    %rdx, %rax
    vmovsd  (%rax), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)

    incq    %rbp
    jmp     .Ltail_loop
.Ltail_done:

    incq    %rbx
    jmp     .Louter_loop
.Louter_done:
    jmp     .Lend

# ---------- Scalar path (n < 4) ----------
.Lscalar_path:
    # i loop
    xorl    %ebx, %ebx
.Lscalar_outer:
    cmpq    %r12, %rbx
    jge     .Lscalar_outer_done

    # j loop
    xorl    %ebp, %ebp
.Lscalar_j:
    cmpq    %r13, %rbp
    jge     .Lscalar_j_done

    # acc = 0
    vxorpd  %xmm1, %xmm1, %xmm1

    # k loop
    movq    %rbx, %rcx
    incq    %rcx
.Lscalar_k:
    cmpq    %r12, %rcx
    jge     .Lscalar_k_done

    # a = A[k][i]
    movq    %r14, %rax
    movq    %rcx, %rdx
    imulq   %r12, %rdx
    addq    %rbx, %rdx
    shlq    $3, %rdx
    addq    %rdx, %rax
    vmovsd  (%rax), %xmm2

    # b = B[k][j]
    movq    %r15, %rax
    movq    %rcx, %rdx
    imulq   %r9, %rdx
    addq    %rdx, %rax
    movq    %rbp, %rdx
    shlq    $3, %rdx
    addq    %rdx, %rax
    vmovsd  (%rax), %xmm3

    # acc += a*b
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    incq    %rcx
    jmp     .Lscalar_k
.Lscalar_k_done:

    # B[i][j] = alpha * (B[i][j] + acc)
    movq    %r15, %rax
    movq    %rbx, %rdx
    imulq   %r9, %rdx
    addq    %rdx, %rax
    movq    %rbp, %rdx
    shlq    $3, %rdx
    addq    %rdx, %rax
    vmovsd  (%rax), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)

    incq    %rbp
    jmp     .Lscalar_j
.Lscalar_j_done:

    incq    %rbx
    jmp     .Lscalar_outer
.Lscalar_outer_done:

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size trmm, .-trmm
