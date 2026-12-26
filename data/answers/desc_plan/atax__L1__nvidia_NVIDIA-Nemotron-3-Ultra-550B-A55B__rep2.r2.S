.section .text
.global atax
.type atax, @function

atax:
    # Prologue: save callee-saved registers and align stack to 16 bytes
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # 5*8=40, +8=48 -> 16-byte aligned

    # Save arguments in callee-saved registers
    movq    %rcx, %r12          # x base pointer
    movq    %r8,  %r13          # y base pointer
    movq    %r9,  %r14          # tmp base pointer
    movq    %rdx, %r15          # A base pointer

    # Pre-compute constants
    movq    %rsi, %r11          # n
    shlq    $3, %r11            # R11 = n8 = n * 8 (bytes per row)

    movq    %rsi, %r10
    shrq    $2, %r10            # R10 = n_vec = n / 4

    movq    %rsi, %r8
    andq    $3, %r8             # R8 = n_rem = n % 4

    # --- Zero y array ---
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r13, %r9           # y_ptr = y

    # Vector part (4 doubles per iteration)
    movq    %r10, %rcx
    testq   %rcx, %rcx
    jz      .zero_y_rem
.zero_y_vec:
    vmovupd %ymm0, (%r9)
    addq    $32, %r9
    decq    %rcx
    jnz     .zero_y_vec

.zero_y_rem:
    # Scalar remainder part
    movq    %r8, %rcx
    testq   %rcx, %rcx
    jz      .outer_loop_start
.zero_y_rem_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    decq    %rcx
    jnz     .zero_y_rem_loop

.outer_loop_start:
    # --- Outer loop over rows (i = 0 to m-1) ---
    movq    %r15, %rdx          # row_ptr = A (start of current row)
    xorq    %rbx, %rbx          # i = 0

.outer_loop:
    # Save start of current row for the update phase
    movq    %rdx, %rax          # row_start = row_ptr

    # ---- (a) dot product: tmp[i] = row · x ----
    vxorpd  %ymm1, %ymm1, %ymm1       # vector accumulator = 0
    vxorpd  %xmm2, %xmm2, %xmm2       # scalar remainder accumulator = 0
    movq    %r12, %r9                 # x_ptr = x

    # Vector part
    movq    %r10, %rcx
    testq   %rcx, %rcx
    jz      .dot_rem
.dot_vec:
    vmovupd (%rdx), %ymm0             # load 4 doubles from A
    vmulpd  (%r9), %ymm0, %ymm0       # multiply by x
    vaddpd  %ymm0, %ymm1, %ymm1       # accumulate
    addq    $32, %rdx
    addq    $32, %r9
    decq    %rcx
    jnz     .dot_vec

.dot_rem:
    # Scalar remainder part
    movq    %r8, %rcx
    testq   %rcx, %rcx
    jz      .hsum
.dot_rem_loop:
    vmovsd  (%rdx), %xmm0
    vmulsd  (%r9), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    addq    $8, %rdx
    addq    $8, %r9
    decq    %rcx
    jnz     .dot_rem_loop

.hsum:
    # Horizontal sum of YMM1 (4 partial sums) + XMM2 (scalar remainder) -> XMM1
    # XMM1 already holds the low 128 bits of YMM1 (first two partial sums)
    vextractf128 $1, %ymm1, %xmm3     # high 128 bits (last two partial sums)
    vaddpd       %xmm3, %xmm1, %xmm1  # add high to low -> two sums in xmm1
    vhaddpd      %xmm1, %xmm1, %xmm1  # horizontal add -> total vector sum in both lanes
    vaddsd       %xmm2, %xmm1, %xmm1  # add scalar remainder
    vmovsd       %xmm1, (%r14,%rbx,8) # store tmp[i]

    # ---- (b) update y: y += A[i][:] * tmp[i] ----
    vbroadcastsd %xmm1, %ymm2         # YMM2 = {tmp[i], tmp[i], tmp[i], tmp[i]}

    movq    %r13, %r9                 # y_ptr = y

    # Vector part
    movq    %r10, %rcx
    testq   %rcx, %rcx
    jz      .upd_rem
.upd_vec:
    vmovupd (%rax), %ymm0             # load A[i][j..j+3]
    vmulpd  %ymm2, %ymm0, %ymm0       # * tmp[i]
    vaddpd  (%r9), %ymm0, %ymm0       # + y[j..j+3]
    vmovupd %ymm0, (%r9)              # store back
    addq    $32, %rax
    addq    $32, %r9
    decq    %rcx
    jnz     .upd_vec

.upd_rem:
    # Scalar remainder part
    movq    %r8, %rcx
    testq   %rcx, %rcx
    jz      .next_row
.upd_rem_loop:
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0       # * tmp[i] (scalar)
    vaddsd  (%r9), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    addq    $8, %rax
    addq    $8, %r9
    decq    %rcx
    jnz     .upd_rem_loop

.next_row:
    # next row: row_ptr already points to next row (advanced by n8 during dot product)
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .outer_loop

    # --- Epilogue ---
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size atax, .-atax
