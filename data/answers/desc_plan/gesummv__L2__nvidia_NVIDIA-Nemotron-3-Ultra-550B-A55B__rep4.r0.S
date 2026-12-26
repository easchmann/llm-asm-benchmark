.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # ------------------------------------------------------------
    # Prologue: save callee‑saved registers
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Register assignment (System V AMD64 ABI)
    # RDI = n, XMM0 = alpha, XMM1 = beta,
    # RSI = A, RDX = B, RCX = tmp, R8 = x, R9 = y
    # ------------------------------------------------------------
    movq    %rdi, %rbx        # n (callee‑saved)
    movq    %rsi, %r13        # A base (callee‑saved)
    movq    %rdx, %r14        # B base (callee‑saved)
    movq    %rcx, %rbp        # tmp pointer (callee‑saved)
    movq    %r8,  %r15        # x base (callee‑saved)
    # %r9 already holds y pointer (caller‑saved, used as running pointer)

    # stride = n * 8 (bytes per row)
    leaq    (,%rbx,8), %r10

    # outer loop index i = 0
    xorq    %r12, %r12

.Louter:
    # ------------------------------------------------------------
    # Zero vector accumulators for A*x and B*x
    # ------------------------------------------------------------
    vxorpd  %ymm2, %ymm2, %ymm2   # sumA
    vxorpd  %ymm3, %ymm3, %ymm3   # sumB

    # ------------------------------------------------------------
    # Set up inner‑loop pointers for current row
    # ------------------------------------------------------------
    movq    %r13, %rsi            # A_row
    movq    %r14, %rdi            # B_row
    movq    %r15, %r8             # x_ptr

    # ------------------------------------------------------------
    # n_vec = n & ~3 (multiple of 4), remainder = n - n_vec
    # ------------------------------------------------------------
    movq    %rbx, %rax
    andq    $-4, %rax             # n_vec
    movq    %rbx, %rcx
    subq    %rax, %rcx            # rcx = remainder (0..3)

    # ------------------------------------------------------------
    # Vectorised inner loop (4 doubles per iteration)
    # ------------------------------------------------------------
    testq   %rax, %rax
    jz      .Lskip_vector

    leaq    (%r15,%rax,8), %r11   # x_vec_end = x + n_vec*8

.Lvector_loop:
    cmpq    %r11, %r8
    jae     .Lvector_done

    vmovupd (%rsi), %ymm4         # load 4 elements of A
    vmovupd (%rdi), %ymm5         # load 4 elements of B
    vmovupd (%r8),  %ymm6         # load 4 elements of x
    vfmadd231pd %ymm6, %ymm4, %ymm2   # sumA += A * x
    vfmadd231pd %ymm6, %ymm5, %ymm3   # sumB += B * x
    addq    $32, %rsi
    addq    $32, %rdi
    addq    $32, %r8
    jmp     .Lvector_loop

.Lvector_done:

.Lskip_vector:
    # ------------------------------------------------------------
    # Horizontal reduction of YMM2 (sumA) -> XMM2
    # ------------------------------------------------------------
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vshufpd $1, %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # ------------------------------------------------------------
    # Horizontal reduction of YMM3 (sumB) -> XMM3
    # ------------------------------------------------------------
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vshufpd $1, %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    # ------------------------------------------------------------
    # Scalar remainder loop (0..3 elements)
    # ------------------------------------------------------------
    testq   %rcx, %rcx
    jz      .Lstore_result

.Lscalar_loop:
    vmovsd  (%rsi), %xmm4
    vmovsd  (%rdi), %xmm5
    vmovsd  (%r8),  %xmm6
    mulsd   %xmm6, %xmm4
    mulsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm3
    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %r8
    decq    %rcx
    jnz     .Lscalar_loop

.Lstore_result:
    # ------------------------------------------------------------
    # tmp[i] = sumA (A*x for this row)
    # y[i]   = alpha*sumA + beta*sumB
    # ------------------------------------------------------------
    vmovsd  %xmm2, (%rbp)         # tmp[i] = sumA
    mulsd   %xmm0, %xmm2          # alpha * sumA
    mulsd   %xmm1, %xmm3          # beta * sumB
    addsd   %xmm3, %xmm2
    vmovsd  %xmm2, (%r9)          # y[i] = alpha*sumA + beta*sumB

    # ------------------------------------------------------------
    # Advance to next row
    # ------------------------------------------------------------
    addq    %r10, %r13            # A_row += stride
    addq    %r10, %r14            # B_row += stride
    addq    $8, %rbp              # tmp_ptr += 8
    addq    $8, %r9               # y_ptr += 8
    incq    %r12
    cmpq    %rbx, %r12
    jl      .Louter

    # ------------------------------------------------------------
    # Epilogue: restore callee‑saved registers
    # ------------------------------------------------------------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gesummv, .-gesummv
