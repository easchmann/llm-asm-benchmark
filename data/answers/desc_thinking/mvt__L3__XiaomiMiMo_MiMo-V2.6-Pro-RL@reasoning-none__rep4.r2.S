    .text
    .globl mvt
    .type mvt, @function

# x86-64 System V ABI arguments:
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = A

mvt:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %rbx           # rbx = n
    movq  %rsi, %r12           # r12 = x1
    movq  %rdx, %r13           # r13 = x2
    movq  %rcx, %r14           # r14 = y_1
    movq  %r8,  %r15           # r15 = y_2
    movq  %r9,  %rax           # rax = A base

    testq %rbx, %rbx
    jle   .Lmvt_done

    xorq  %r9, %r9             # i = 0
    xorq  %r8, %r8             # element offset = i*n

.Lmvt_main_loop:
    leaq  (%rax, %r8, 8), %rsi # rsi = &A[i][0]

    vxorpd %ymm9, %ymm9, %ymm9
    vbroadcastsd (%r15, %r9, 8), %ymm8   # ymm8 = {y2[i], y2[i], y2[i], y2[i]}

    xorq  %rcx, %rcx           # j = 0

.Lmvt_simd_loop:
    movq  %rbx, %rdi
    subq  %rcx, %rdi           # rdi = n - j
    cmpq  $4, %rdi
    jl    .Lmvt_tail_entry

    vmovupd (%rsi, %rcx, 8), %ymm0   # A[i][j..j+3]
    vmovupd (%r14, %rcx, 8), %ymm1   # y_1[j..j+3]

    # x1 accumulator
    vmulpd %ymm1, %ymm0, %ymm2
    vaddpd %ymm2, %ymm9, %ymm9

    # x2 update
    vmovupd (%r13, %rcx, 8), %ymm3   # x2[j..j+3]
    vmulpd %ymm8, %ymm0, %ymm4       # A[i][j..j+3] * y_2[i]
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r13, %rcx, 8)

    addq  $4, %rcx
    jmp   .Lmvt_simd_loop

.Lmvt_tail_entry:
    cmpq  %rcx, %rbx
    je    .Lmvt_vec_done

.Lmvt_scalar_loop:
    movsd (%rsi, %rcx, 8), %xmm0
    movsd (%r14, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm9         # legacy SSE, does not clobber ymm9[255:128]

    movsd (%rsi, %rcx, 8), %xmm2
    movsd (%r15, %r9, 8), %xmm3   # y_2[i]
    mulsd %xmm3, %xmm2
    movsd (%r13, %rcx, 8), %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, (%r13, %rcx, 8)

    incq  %rcx
    cmpq  %rcx, %rbx
    jne   .Lmvt_scalar_loop

.Lmvt_vec_done:
    # Horizontal reduce ymm9 -> scalar in xmm0[0]
    vextractf128 $1, %ymm9, %xmm1
    vaddpd  %xmm1, %xmm9, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    movsd (%r12, %r9, 8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    movsd %xmm1, (%r12, %r9, 8)

    incq  %r9
    addq  %rbx, %r8            # advance row offset by n elements
    cmpq  %r9, %rbx
    jne   .Lmvt_main_loop

.Lmvt_done:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
