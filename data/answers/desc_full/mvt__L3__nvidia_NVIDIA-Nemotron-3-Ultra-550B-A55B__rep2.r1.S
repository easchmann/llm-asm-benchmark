.section .text
.globl mvt
.type mvt, @function

mvt:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12

    # Register assignment:
    # %r10 = n
    # %r11 = stride (n * 8)
    # %r12 = current row pointer (A + i * stride)
    # %rdi = n - 4 (for vector loop bound)
    # %rbx = i (outer loop index)
    # %rax = j (inner loop index)
    # %rsi = x1, %rcx = y_1, %rdx = x2, %r8 = y_2, %r9 = A (base)

    movq    %rdi, %r10            # n
    leaq    (,%r10,8), %r11       # stride = n * 8
    movq    %r9, %r12             # row_ptr = A
    movq    %r10, %rdi
    subq    $4, %rdi              # %rdi = n - 4
    xorq    %rbx, %rbx            # i = 0

# Loop 1: x1 += A * y_1
.Loop1_outer:
    cmpq    %r10, %rbx
    jge     .Loop1_done

    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator = 0
    xorq    %rax, %rax            # j = 0

.Loop1_inner_vec:
    cmpq    %rdi, %rax
    ja      .Loop1_inner_vec_done

    vmovupd (%r12,%rax,8), %ymm1      # load A[i][j:j+4]
    vmovupd (%rcx,%rax,8), %ymm2      # load y_1[j:j+4]
    vfmadd132pd %ymm1, %ymm2, %ymm0   # acc += A * y_1

    addq    $4, %rax
    jmp     .Loop1_inner_vec

.Loop1_inner_vec_done:
    # Horizontal sum of %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Scalar remainder
    cmpq    %r10, %rax
    jge     .Loop1_store

.Loop1_scalar:
    vmovsd  (%r12,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %r10, %rax
    jl      .Loop1_scalar

.Loop1_store:
    vmovsd  (%rsi,%rbx,8), %xmm1      # load x1[i]
    vaddsd  %xmm0, %xmm1, %xmm1       # add sum
    vmovsd  %xmm1, (%rsi,%rbx,8)      # store x1[i]

    incq    %rbx
    addq    %r11, %r12                # row_ptr += stride
    jmp     .Loop1_outer

.Loop1_done:

# Loop 2: x2 += A^T * y_2
    movq    %r9, %r12             # reset row_ptr = A
    xorq    %rbx, %rbx            # i = 0

.Loop2_outer:
    cmpq    %r10, %rbx
    jge     .Loop2_done

    # Broadcast y_2[i] to all 4 lanes of %ymm0 without using vpbroadcastsd (reg,reg)
    vmovsd  (%r8,%rbx,8), %xmm0   # load y_2[i]
    vmovsd  %xmm0, %xmm1          # copy to xmm1
    vpunpcklqdq %xmm1, %xmm1, %xmm1  # duplicate low qword -> [val, val]
    vmovapd %xmm1, %xmm0          # xmm0 = [val, val] (low lane of ymm0)
    vinsertf128 $1, %xmm1, %ymm0, %ymm0 # insert to high lane -> ymm0 = [val, val, val, val]

    xorq    %rax, %rax            # j = 0

.Loop2_inner_vec:
    cmpq    %rdi, %rax
    ja      .Loop2_inner_vec_done

    vmovupd (%r12,%rax,8), %ymm1      # load A[i][j:j+4]
    vmovupd (%rdx,%rax,8), %ymm2      # load x2[j:j+4]
    vfmadd132pd %ymm0, %ymm1, %ymm2   # x2 += y_2[i] * A
    vmovupd %ymm2, (%rdx,%rax,8)      # store x2[j:j+4]

    addq    $4, %rax
    jmp     .Loop2_inner_vec

.Loop2_inner_vec_done:
    # Scalar remainder
    cmpq    %r10, %rax
    jge     .Loop2_outer_next

.Loop2_scalar:
    vmovsd  (%r12,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1       # y_2[i] * A[i][j] (xmm0 has broadcast val in low lane)
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    addq    $1, %rax
    cmpq    %r10, %rax
    jl      .Loop2_scalar

.Loop2_outer_next:
    incq    %rbx
    addq    %r11, %r12                # row_ptr += stride
    jmp     .Loop2_outer

.Loop2_done:

# Epilogue
    popq    %r12
    popq    %rbx
    ret

.size mvt, .-mvt
