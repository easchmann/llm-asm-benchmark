.globl atax
.type atax, @function
atax:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64):
    # RDI = m, RSI = n, RDX = A, RCX = x, R8 = y, R9 = tmp
    movq    %rdi, %rbx        # m
    movq    %rsi, %rbp        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # x
    movq    %r8,  %r14        # y
    movq    %r9,  %r15        # tmp

    # Compute stride = n * 8 (bytes per row)
    movq    %rbp, %r10
    shlq    $3, %r10          # stride in bytes

    # Zero y array (n doubles)
    xorq    %rax, %rax        # index = 0
    testq   %rbp, %rbp
    jz      .zero_done
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rbp, %rcx
    shrq    $2, %rcx          # number of 4-double chunks
    jz      .zero_scalar
.zero_vec:
    vmovapd %ymm0, (%r14, %rax, 8)
    addq    $4, %rax
    decq    %rcx
    jnz     .zero_vec
.zero_scalar:
    movq    %rbp, %rcx
    andq    $3, %rcx          # remainder (0-3)
    jz      .zero_done
.zero_scalar_loop:
    movq    $0, (%r14, %rax, 8)
    incq    %rax
    decq    %rcx
    jnz     .zero_scalar_loop
.zero_done:

    # Outer loop over rows i = 0 .. m-1
    xorq    %rdi, %rdi        # i = 0
    movq    %r12, %rsi        # row_ptr = A

.outer_loop:
    cmpq    %rbx, %rdi
    jge     .outer_done

    # --- Dot product: tmp[i] = row_i * x ---
    vxorpd  %ymm0, %ymm0, %ymm0       # vector accumulator (4 lanes)
    movq    %rbp, %rax                # n
    shrq    $2, %rax                  # number of 4-double chunks
    jz      .dot_scalar_only
    movq    %rsi, %r11                # row_ptr
    movq    %r13, %r9                 # x_ptr
.dot_vec_loop:
    vmovapd (%r11), %ymm1
    vmovapd (%r9), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r11
    addq    $32, %r9
    decq    %rax
    jnz     .dot_vec_loop

    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0       # sum in low 64 bits of xmm0

.dot_scalar_only:
    # Scalar remainder (n % 4)
    movq    %rbp, %rax
    andq    $3, %rax
    jz      .dot_store
    vxorpd  %xmm1, %xmm1, %xmm1       # scalar remainder accumulator
    # r11 and r9 already point to remainder start (or to row/x if no vector loop)
    cmpq    $0, %r11                  # if vector loop not run, set pointers
    jne     .dot_scalar_loop
    movq    %rsi, %r11
    movq    %r13, %r9
.dot_scalar_loop:
    vmovsd  (%r11), %xmm3
    vmovsd  (%r9), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    addq    $8, %r11
    addq    $8, %r9
    decq    %rax
    jnz     .dot_scalar_loop
    vaddsd  %xmm1, %xmm0, %xmm0

.dot_store:
    vmovsd  %xmm0, (%r15, %rdi, 8)    # tmp[i] = dot product

    # --- AXPY: y += tmp[i] * row_i ---
    vbroadcastsd (%r15, %rdi, 8), %ymm5   # broadcast tmp[i] to 4 lanes
    movq    %rbp, %rax
    shrq    $2, %rax                  # number of 4-double chunks
    jz      .axpy_scalar
    movq    %rsi, %r11                # row_ptr
    movq    %r14, %r9                 # y_ptr
.axpy_vec_loop:
    vmovapd (%r11), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vaddpd  (%r9), %ymm0, %ymm0
    vmovapd %ymm0, (%r9)
    addq    $32, %r11
    addq    $32, %r9
    decq    %rax
    jnz     .axpy_vec_loop

.axpy_scalar:
    movq    %rbp, %rax
    andq    $3, %rax                  # remainder (0-3)
    jz      .axpy_done
    cmpq    $0, %r11
    jne     .axpy_scalar_loop
    movq    %rsi, %r11
    movq    %r14, %r9
.axpy_scalar_loop:
    vmovsd  (%r11), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0       # xmm5 has tmp[i] in low 64 bits
    vaddsd  (%r9), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    addq    $8, %r11
    addq    $8, %r9
    decq    %rax
    jnz     .axpy_scalar_loop

.axpy_done:
    # Next row
    incq    %rdi
    addq    %r10, %rsi                # row_ptr += stride
    jmp     .outer_loop

.outer_done:
    vzeroupper
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size atax, .-atax
