.section .text
.globl cholesky
.type cholesky, @function
cholesky:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = A (base pointer)
    xorq    %rbx, %rbx          # rbx = j = 0

.Louter_loop:
    # Compute row_j = A + j * n * 8
    movq    %rbx, %rax
    imulq   %r12, %rax          # rax = j * n
    leaq    (%r13,%rax,8), %r14 # r14 = row_j

    # Load A[j][j] into xmm0
    leaq    (%r14,%rbx,8), %rax
    vmovsd  (%rax), %xmm0

    # Compute dot product of row_j[0..j-1] with itself if j > 0
    testq   %rbx, %rbx
    jz      .Ldiag_done

    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = 0
    movq    %rbx, %rcx              # rcx = length = j
    movq    %r14, %rdi              # rdi = row_j (p)
    movq    %r14, %rsi              # rsi = row_j (q)

.Ldot_loop_diag:
    cmpq    $4, %rcx
    jb      .Ldot_scalar_diag
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rdi
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Ldot_loop_diag

.Ldot_scalar_diag:
    testq   %rcx, %rcx
    jz      .Ldot_hsum_diag
    vmovsd  (%rdi), %xmm1
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    decq    %rcx
    jz      .Ldot_hsum_diag
    addq    $8, %rdi
    addq    $8, %rsi
    vmovsd  (%rdi), %xmm1
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    decq    %rcx
    jz      .Ldot_hsum_diag
    addq    $8, %rdi
    addq    $8, %rsi
    vmovsd  (%rdi), %xmm1
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_hsum_diag:
    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm1            # xmm1 = dot product

    # d = A[j][j] - dot
    vsubsd  %xmm1, %xmm0, %xmm0

.Ldiag_done:
    # Check if d > 0
    vxorpd  %xmm1, %xmm1, %xmm1     # xmm1 = 0
    ucomisd %xmm1, %xmm0
    jbe     .Lreturn_jplus1         # if d <= 0 or unordered

    # sqrt(d)
    vsqrtsd %xmm0, %xmm0, %xmm0

    # Store sqrt(d) to A[j][j] and save on stack for division
    leaq    (%r14,%rbx,8), %rax
    vmovsd  %xmm0, (%rax)
    subq    $8, %rsp
    vmovsd  %xmm0, (%rsp)           # store sqrt_d on stack

    # Inner loop over i = j+1 .. n-1
    movq    %rbx, %r15
    incq    %r15                    # r15 = i = j+1

.Linner_loop:
    cmpq    %r12, %r15
    jge     .Linner_done

    # Compute row_i = A + i * n * 8
    movq    %r15, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r8      # r8 = row_i base

    # Dot product of row_i[0..j-1] and row_j[0..j-1]
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rbx, %rcx
    movq    %r8, %rdi               # rdi = row_i (will advance)
    movq    %r14, %rsi              # rsi = row_j (will advance)

.Ldot_loop_inner:
    cmpq    $4, %rcx
    jb      .Ldot_scalar_inner
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rdi
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Ldot_loop_inner

.Ldot_scalar_inner:
    testq   %rcx, %rcx
    jz      .Ldot_hsum_inner
    vmovsd  (%rdi), %xmm1
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    decq    %rcx
    jz      .Ldot_hsum_inner
    addq    $8, %rdi
    addq    $8, %rsi
    vmovsd  (%rdi), %xmm1
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    decq    %rcx
    jz      .Ldot_hsum_inner
    addq    $8, %rdi
    addq    $8, %rsi
    vmovsd  (%rdi), %xmm1
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_hsum_inner:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm1            # xmm1 = dot product

    # Load A[i][j], compute (A[i][j] - dot) / sqrt_d, store back
    leaq    (%r8,%rbx,8), %rax
    vmovsd  (%rax), %xmm0
    vsubsd  %xmm1, %xmm0, %xmm0
    vdivsd  (%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    incq    %r15
    jmp     .Linner_loop

.Linner_done:
    addq    $8, %rsp                # pop sqrt_d

    incq    %rbx                    # j++
    cmpq    %r12, %rbx
    jl      .Louter_loop

.Lreturn_zero:
    xorq    %rax, %rax
    jmp     .Lepilogue

.Lreturn_jplus1:
    movq    %rbx, %rax
    incq    %rax                    # return j+1

.Lepilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size cholesky, .-cholesky
