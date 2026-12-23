.section .text
.globl mvt
.type mvt, @function

mvt:
    # Prologue: save callee-saved registers and align stack
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # 5 pushes = 40 bytes, +8 = 48 (16-byte aligned)

    # Save arguments into callee-saved / dedicated registers
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # x1
    movq    %rdx, %r10          # x2 (caller-saved, no calls)
    movq    %rcx, %r14          # y_1
    movq    %r8,  %r11          # y_2 (caller-saved, no calls)
    movq    %r9,  %r15          # A

    # Precompute constants
    movq    %r12, %rax
    shlq    $3, %rax            # stride = n * 8 (bytes per row)
    movq    %r12, %r8
    andq    $-4, %r8            # vec_limit = n & ~3 (largest multiple of 4 <= n)

    # ------------------------------------------------------------------
    # Kernel 1: x1 += A * y_1   (row-wise dot products)
    # ------------------------------------------------------------------
    xorq    %rbx, %rbx          # i = 0
    movq    %r15, %rdi          # row_ptr = A

.Lkernel1_outer:
    cmpq    %r12, %rbx
    jge     .Lkernel1_done

    vxorpd  %ymm0, %ymm0, %ymm0 # vector accumulator = 0
    xorq    %rcx, %rcx          # j = 0

.Lkernel1_vec_loop:
    cmpq    %r8, %rcx
    jge     .Lkernel1_vec_done

    vmovupd (%r14, %rcx, 8), %ymm1       # load 4 y_1 elements
    vmovupd (%rdi, %rcx, 8), %ymm2       # load 4 A[i][j] elements
    vfmadd231pd %ymm1, %ymm2, %ymm0      # ymm0 += ymm1 * ymm2

    addq    $4, %rcx
    jmp     .Lkernel1_vec_loop

.Lkernel1_vec_done:
    # Scalar remainder for j = vec_limit .. n-1
    vxorpd  %xmm3, %xmm3, %xmm3       # scalar accumulator = 0
    movq    %r8, %rcx                 # j = vec_limit

.Lkernel1_scalar_loop:
    cmpq    %r12, %rcx
    jge     .Lkernel1_scalar_done

    vmovsd  (%r14, %rcx, 8), %xmm4    # y_1[j]
    vmovsd  (%rdi, %rcx, 8), %xmm5    # A[i][j]
    vmulsd  %xmm5, %xmm4, %xmm4       # xmm4 = y_1[j] * A[i][j]
    vaddsd  %xmm4, %xmm3, %xmm3       # scalar_sum += ...

    incq    %rcx
    jmp     .Lkernel1_scalar_loop

.Lkernel1_scalar_done:
    # Horizontal reduction of ymm0 (4 doubles) -> xmm0 (low 64 bits = sum)
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0       # add low + high -> 2 doubles
    vhaddpd %xmm0, %xmm0, %xmm0       # horizontal add -> sum in both lanes
    vaddsd  %xmm3, %xmm0, %xmm0       # add scalar remainder

    # x1[i] += sum
    vmovsd  (%r13, %rbx, 8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13, %rbx, 8)

    # Next row
    incq    %rbx
    addq    %rax, %rdi                # row_ptr += stride
    jmp     .Lkernel1_outer

.Lkernel1_done:

    # ------------------------------------------------------------------
    # Kernel 2: x2 += A^T * y_2   (column-wise, done by row-wise accumulation)
    # ------------------------------------------------------------------
    xorq    %rbx, %rbx          # j = 0
    movq    %r15, %rdi          # row_ptr = A

.Lkernel2_outer:
    cmpq    %r12, %rbx
    jge     .Lkernel2_done

    # Broadcast y_2[j] to all 4 lanes of ymm3
    vbroadcastsd (%r11, %rbx, 8), %ymm3

    xorq    %rcx, %rcx          # i = 0

.Lkernel2_vec_loop:
    cmpq    %r8, %rcx
    jge     .Lkernel2_vec_done

    vmovupd (%r10, %rcx, 8), %ymm1       # load 4 x2 elements
    vmovupd (%rdi, %rcx, 8), %ymm0       # load 4 A[j][i] elements (row j)
    vfmadd231pd %ymm3, %ymm0, %ymm1      # ymm1 += ymm3 * ymm0
    vmovupd %ymm1, (%r10, %rcx, 8)       # store back to x2

    addq    $4, %rcx
    jmp     .Lkernel2_vec_loop

.Lkernel2_vec_done:
    # Scalar remainder for i = vec_limit .. n-1
    movq    %r8, %rcx                 # i = vec_limit

.Lkernel2_scalar_loop:
    cmpq    %r12, %rcx
    jge     .Lkernel2_scalar_done

    vmovsd  (%rdi, %rcx, 8), %xmm0    # A[j][i]
    vmovsd  (%r10, %rcx, 8), %xmm1    # x2[i]
    vmulsd  %xmm3, %xmm0, %xmm0       # xmm0 = A[j][i] * y_2[j]  (xmm3 low 64 bits = y_2[j])
    vaddsd  %xmm0, %xmm1, %xmm1       # x2[i] += ...
    vmovsd  %xmm1, (%r10, %rcx, 8)    # store back

    incq    %rcx
    jmp     .Lkernel2_scalar_loop

.Lkernel2_scalar_done:
    # Next row of A (next column of A^T)
    incq    %rbx
    addq    %rax, %rdi                # row_ptr += stride
    jmp     .Lkernel2_outer

.Lkernel2_done:

    # Epilogue
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size mvt, .-mvt
