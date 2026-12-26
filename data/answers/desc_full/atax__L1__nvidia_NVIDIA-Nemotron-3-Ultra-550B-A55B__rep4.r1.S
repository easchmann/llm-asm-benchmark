.section .text
.globl atax
.type atax, @function
.align 16
atax:
    .cfi_startproc
    # Prologue: save callee-saved registers
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq   %r12
    .cfi_def_cfa_offset 24
    .cfi_offset %r12, -24
    pushq   %r13
    .cfi_def_cfa_offset 32
    .cfi_offset %r13, -32
    pushq   %r14
    .cfi_def_cfa_offset 40
    .cfi_offset %r14, -40
    pushq   %r15
    .cfi_def_cfa_offset 48
    .cfi_offset %r15, -48

    # Save arguments in callee-saved registers
    movq    %rdi, %rbx          # rbx = m
    movq    %rsi, %r12          # r12 = n
    movq    %rdx, %r13          # r13 = A (base)
    movq    %rcx, %r14          # r14 = x (base)
    movq    %r8,  %r15          # r15 = y (base)
    # r9 = tmp (base) – keep in r9 (caller-saved)

    # ------------------------------------------------------------
    # Initialize y[0..n-1] = 0.0
    # ------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r15, %rdi          # rdi = y pointer
    movq    %r12, %rax
    shrq    $2, %rax            # rax = n/4 (vector iterations)
    testq   %rax, %rax
    jz      .Lzero_scalar
.Lzero_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     .Lzero_vec
.Lzero_scalar:
    movq    %r12, %rax
    andq    $3, %rax            # rax = n%4
    testq   %rax, %rax
    jz      .Louter_loop
    vxorpd  %xmm0, %xmm0, %xmm0
.Lzero_scalar_loop:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rax
    jnz     .Lzero_scalar_loop

    # ------------------------------------------------------------
    # Outer loop over rows i = 0 .. m-1
    # ------------------------------------------------------------
.Louter_loop:
    movq    %r13, %r10          # r10 = current row pointer (A + i*n*8)
    testq   %rbx, %rbx
    jz      .Lend               # m >= 1 per spec, but safe

.Lrow_loop:
    # ---------- Compute tmp[i] = dot(row_i, x) ----------
    vxorpd  %ymm1, %ymm1, %ymm1     # vector accumulator = 0
    vxorpd  %xmm2, %xmm2, %xmm2     # scalar remainder accumulator = 0
    movq    %r10, %rdi              # rdi = row pointer
    movq    %r14, %rsi              # rsi = x pointer
    movq    %r12, %rcx              # rcx = n
    movq    %rcx, %rax
    shrq    $2, %rax                # rax = n/4
    testq   %rax, %rax
    jz      .Ldot_scalar
.Ldot_vec:
    vmovupd (%rdi), %ymm3           # load 4 elements from row
    vmovupd (%rsi), %ymm4           # load 4 elements from x
    vmulpd  %ymm4, %ymm3, %ymm3     # ymm3 = row * x
    vaddpd  %ymm3, %ymm1, %ymm1     # accumulator += ymm3
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rax
    jnz     .Ldot_vec
.Ldot_scalar:
    movq    %rcx, %rax
    andq    $3, %rax                # rax = n%4
    testq   %rax, %rax
    jz      .Ldot_hadd
.Ldot_scalar_loop:
    vmovsd  (%rdi), %xmm3
    vmulsd  (%rsi), %xmm3, %xmm3    # xmm3 = row * x
    vaddsd  %xmm3, %xmm2, %xmm2     # scalar accumulator += xmm3
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rax
    jnz     .Ldot_scalar_loop

.Ldot_hadd:
    # Horizontal sum of ymm1 (4 doubles) -> scalar in xmm1
    vextractf128 $1, %ymm1, %xmm3   # high 128 bits
    vaddpd  %xmm3, %xmm1, %xmm1     # add high to low
    vhaddpd %xmm1, %xmm1, %xmm1     # xmm1[63:0] = sum of all 4 vector lanes
    # Add scalar remainder
    vaddsd  %xmm2, %xmm1, %xmm1

    # Store tmp[i]
    vmovsd  %xmm1, (%r9)
    addq    $8, %r9                 # advance tmp pointer

    # Broadcast tmp[i] to all lanes of ymm2 for axpy
    vbroadcastsd %xmm1, %ymm2

    # ---------- y += tmp[i] * row_i ----------
    movq    %r10, %rdi              # rdi = row pointer (reset)
    movq    %r15, %rsi              # rsi = y pointer
    movq    %r12, %rcx              # rcx = n
    movq    %rcx, %rax
    shrq    $2, %rax                # rax = n/4
    testq   %rax, %rax
    jz      .Laxpy_scalar
.Laxpy_vec:
    vmovupd (%rdi), %ymm3           # load 4 elements from row
    vmulpd  %ymm2, %ymm3, %ymm3     # ymm3 = row * tmp[i]
    vmovupd (%rsi), %ymm4           # load 4 elements from y
    vaddpd  %ymm3, %ymm4, %ymm4     # ymm4 = y + row*tmp[i]
    vmovupd %ymm4, (%rsi)           # store back to y
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rax
    jnz     .Laxpy_vec
.Laxpy_scalar:
    movq    %rcx, %rax
    andq    $3, %rax                # rax = n%4
    testq   %rax, %rax
    jz      .Lrow_done
.Laxpy_scalar_loop:
    vmovsd  (%rdi), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3     # xmm1 holds tmp[i] in low 64 bits
    vmovsd  (%rsi), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rax
    jnz     .Laxpy_scalar_loop

.Lrow_done:
    # Advance row pointer by n*8 bytes
    leaq    (%r10,%r12,8), %r10     # r10 += n*8
    # Decrement row counter
    decq    %rbx
    jnz     .Lrow_loop

.Lend:
    # Clean up AVX upper state
    vzeroupper

    # Epilogue: restore callee-saved registers
    popq    %r15
    .cfi_def_cfa_offset 40
    popq    %r14
    .cfi_def_cfa_offset 32
    popq    %r13
    .cfi_def_cfa_offset 24
    popq    %r12
    .cfi_def_cfa_offset 16
    popq    %rbx
    .cfi_def_cfa_offset 8
    ret
    .cfi_endproc
.size atax, .-atax
