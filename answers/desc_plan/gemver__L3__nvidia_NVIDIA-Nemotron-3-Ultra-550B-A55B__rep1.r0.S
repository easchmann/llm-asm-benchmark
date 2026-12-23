#include <x86intrin.h>

.section .text
.align 16
.globl gemver
.type gemver,@function

gemver:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12

    # ------------------------------------------------------------
    # Compute common constants: row_stride (RBX) and vec_limit_bytes (R12)
    # RDI = n
    # ------------------------------------------------------------
    movq    %rdi, %rbx            # RBX = n
    shlq    $3, %rbx              # RBX = row_stride = n * 8 (bytes per row)
    movq    %rdi, %r12            # R12 = n
    andq    $-4, %r12             # R12 = n rounded down to multiple of 4
    shlq    $3, %r12              # R12 = vec_limit_bytes = (n & -4) * 8

    # ------------------------------------------------------------
    # Step 1: A += u1*v1^T + u2*v2^T
    # Registers at entry:
    #   RSI = A, RDX = u1, RCX = v1, R8 = u2, R9 = v2
    #   RDI = n, RBX = row_stride, R12 = vec_limit_bytes
    # ------------------------------------------------------------
    xorq    %r10, %r10            # i = 0
.i_loop:
    # row_ptr = A + i * row_stride
    movq    %r10, %r11
    imulq   %rbx, %r11
    addq    %rsi, %r11            # R11 = &A[i][0]

    # Broadcast u1[i] to YMM0, u2[i] to YMM1
    vmovsd  (%rdx,%r10,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmovsd  (%r8,%r10,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    xorq    %rax, %rax            # j_offset = 0
.j_vec_loop:
    cmpq    %r12, %rax
    jge     .j_scalar_loop

    vmovupd (%rcx,%rax), %ymm2    # v1[j..j+3]
    vmovupd (%r9,%rax), %ymm3     # v2[j..j+3]
    vmulpd  %ymm0, %ymm2, %ymm2   # u1[i] * v1
    vmulpd  %ymm1, %ymm3, %ymm3   # u2[i] * v2
    vaddpd  %ymm3, %ymm2, %ymm2   # combined outer product
    vmovupd (%r11,%rax), %ymm4    # A[i,j..j+3]
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax)    # store back

    addq    $32, %rax             # next 4 doubles (32 bytes)
    jmp     .j_vec_loop

.j_scalar_loop:
    cmpq    %rbx, %rax            # RBX = n*8 (byte limit)
    jge     .i_next

    vmovsd  (%rcx,%rax), %xmm2    # v1[j]
    vmulsd  %xmm0, %xmm2, %xmm2   # u1[i] * v1[j]
    vmovsd  (%r9,%rax), %xmm3     # v2[j]
    vmulsd  %xmm1, %xmm3, %xmm3   # u2[i] * v2[j]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  (%r11,%rax), %xmm4    # A[i,j]
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax)

    addq    $8, %rax
    jmp     .j_scalar_loop

.i_next:
    incq    %r10
    cmpq    %rdi, %r10
    jl      .i_loop

    # ------------------------------------------------------------
    # Step 2: x = x + z + beta * A^T * y
    # Load stack arguments: w, x, y, z
    # Stack layout after pushes: [RSP] = rbx, [RSP+8] = r12, [RSP+16] = ret,
    # [RSP+24] = w, [RSP+32] = x, [RSP+40] = y, [RSP+48] = z
    # ------------------------------------------------------------
    movq    24(%rsp), %rdx        # w
    movq    32(%rsp), %rcx        # x
    movq    40(%rsp), %r8         # y
    movq    48(%rsp), %r9         # z

    # 2.1: x += z (vectorized)
    xorq    %rax, %rax
.x_add_z_vec:
    cmpq    %r12, %rax
    jge     .x_add_z_scalar
    vmovupd (%r9,%rax), %ymm2     # z
    vmovupd (%rcx,%rax), %ymm3    # x
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax)
    addq    $32, %rax
    jmp     .x_add_z_vec

.x_add_z_scalar:
    cmpq    %rbx, %rax
    jge     .step2b
    vmovsd  (%r9,%rax), %xmm2
    vmovsd  (%rcx,%rax), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax)
    addq    $8, %rax
    jmp     .x_add_z_scalar

.step2b:
    # Broadcast beta to YMM0
    vbroadcastsd %xmm1, %ymm0     # YMM0 = beta
    xorq    %r10, %r10            # j = 0
.j_loop:
    # row_ptr = A + j * row_stride
    movq    %r10, %r11
    imulq   %rbx, %r11
    addq    %rsi, %r11            # R11 = &A[j][0]

    # Broadcast y[j] to YMM1
    vmovsd  (%r8,%r10,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    xorq    %rax, %rax            # i_offset = 0
.i_vec_loop:
    cmpq    %r12, %rax
    jge     .i_scalar_loop

    vmovupd (%r11,%rax), %ymm2    # A[j, i..i+3]
    vmovupd (%rcx,%rax), %ymm3    # x[i..i+3]
    vmulpd  %ymm1, %ymm2, %ymm2   # A * y[j]
    vmulpd  %ymm0, %ymm2, %ymm2   # * beta
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax)    # store back to x

    addq    $32, %rax
    jmp     .i_vec_loop

.i_scalar_loop:
    cmpq    %rbx, %rax
    jge     .j_next
    vmovsd  (%r11,%rax), %xmm2    # A[j,i]
    vmulsd  %xmm1, %xmm2, %xmm2   # * y[j]
    vmulsd  %xmm0, %xmm2, %xmm2   # * beta (xmm0 = beta scalar)
    vmovsd  (%rcx,%rax), %xmm3    # x[i]
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax)
    addq    $8, %rax
    jmp     .i_scalar_loop

.j_next:
    incq    %r10
    cmpq    %rdi, %r10
    jl      .j_loop

    # ------------------------------------------------------------
    # Step 3: w = w + alpha * A * x
    # Registers now: RDX = w, RCX = x, RSI = A, RDI = n
    # RBX = row_stride, R12 = vec_limit_bytes
    # Alpha in XMM0, Beta in XMM1 (but we need alpha)
    # ------------------------------------------------------------
    vbroadcastsd %xmm0, %ymm0     # YMM0 = alpha
    xorq    %r10, %r10            # i = 0
.i_loop3:
    # row_ptr = A + i * row_stride
    movq    %r10, %r11
    imulq   %rbx, %r11
    addq    %rsi, %r11            # R11 = &A[i][0]

    vxorpd  %ymm1, %ymm1, %ymm1   # vector accumulator = 0
    vxorpd  %xmm4, %xmm4, %xmm4   # scalar remainder accumulator = 0

    xorq    %rax, %rax            # j_offset = 0
.j_vec_loop3:
    cmpq    %r12, %rax
    jge     .j_scalar_loop3

    vmovupd (%r11,%rax), %ymm2    # A[i, j..j+3]
    vmovupd (%rcx,%rax), %ymm3    # x[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $32, %rax
    jmp     .j_vec_loop3

.j_scalar_loop3:
    cmpq    %rbx, %rax
    jge     .hsum

    vmovsd  (%r11,%rax), %xmm2    # A[i,j]
    vmulsd  (%rcx,%rax), %xmm2, %xmm2  # * x[j]
    vaddsd  %xmm2, %xmm4, %xmm4
    addq    $8, %rax
    jmp     .j_scalar_loop3

.hsum:
    # Horizontal sum of YMM1 (4 doubles) + scalar remainder
    vextractf128 $1, %ymm1, %xmm2     # high 128 bits
    vaddpd  %xmm2, %xmm1, %xmm1       # add high to low
    vhaddpd %xmm1, %xmm1, %xmm1       # horizontal add -> xmm1[0] = sum of 4
    vaddsd  %xmm4, %xmm1, %xmm1       # add scalar remainder
    vmulsd  %xmm0, %xmm1, %xmm1       # * alpha (xmm0 = alpha scalar)

    # w[i] += alpha * (A*x)
    vmovsd  (%rdx,%r10,8), %xmm2      # w[i]
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r10,8)

    incq    %r10
    cmpq    %rdi, %r10
    jl      .i_loop3

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
