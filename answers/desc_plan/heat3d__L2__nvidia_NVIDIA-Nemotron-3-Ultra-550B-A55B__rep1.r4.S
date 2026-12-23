.section .rodata
.align 32
const_2:
    .double 2.0
const_0_125:
    .double 0.125

.section .text
.globl heat3d
.type heat3d, @function

# Macro for the inner kernel (one phase: src -> dst)
# Uses registers:
#   rdx = src base, rcx = dst base
#   rsi = stride_j, rdi = stride_i
#   r10 = -stride_j, r11 = -stride_i
#   rbp = vector_loop_byte_count
#   r12 = n, r13 = n_minus_1
#   Stack: 0=src_i_base, 8=dst_i_base, 16=i_counter, 24=j_counter
.macro INNER_KERNEL suffix
    movq $1, %r8
    movq %r8, 16(%rsp)          # i_counter = 1
.i_loop_\suffix:
    movq 16(%rsp), %r8
    cmpq %r13, %r8
    jge .i_loop_done_\suffix

    # src_i_base = rdx + i * stride_i
    movq %r8, %rax
    imulq %rdi, %rax
    addq %rdx, %rax
    movq %rax, 0(%rsp)          # save src_i_base

    # dst_i_base = rcx + i * stride_i
    movq %r8, %rax
    imulq %rdi, %rax
    addq %rcx, %rax
    movq %rax, 8(%rsp)          # save dst_i_base

    movq $1, %r9
    movq %r9, 24(%rsp)          # j_counter = 1
.j_loop_\suffix:
    movq 24(%rsp), %r9
    cmpq %r13, %r9
    jge .j_loop_done_\suffix

    # src_k_ptr = src_i_base + j * stride_j + 8
    movq 0(%rsp), %rax          # src_i_base
    movq %r9, %r8
    imulq %rsi, %r8
    addq %rax, %r8
    addq $8, %r8                # r8 = src_k_ptr

    # dst_k_ptr = dst_i_base + j * stride_j + 8
    movq 8(%rsp), %rax          # dst_i_base
    imulq %rsi, %r9
    addq %rax, %r9
    addq $8, %r9                # r9 = dst_k_ptr

    leaq (%r8, %rbp), %rax      # rax = vector_end_ptr

.vector_loop_\suffix:
    cmpq %rax, %r8
    jge .vector_done_\suffix

    vmovupd (%r8), %ymm0
    vmovupd -8(%r8), %ymm1
    vmovupd 8(%r8), %ymm2
    vmovupd (%r8,%r10), %ymm3
    vmovupd (%r8,%rsi), %ymm4
    vmovupd (%r8,%r11), %ymm5
    vmovupd (%r8,%rdi), %ymm6

    vmulpd %ymm8, %ymm0, %ymm7
    vsubpd %ymm7, %ymm2, %ymm7
    vaddpd %ymm1, %ymm7, %ymm7

    vmulpd %ymm8, %ymm0, %ymm12
    vsubpd %ymm12, %ymm4, %ymm12
    vaddpd %ymm3, %ymm12, %ymm12

    vmulpd %ymm8, %ymm0, %ymm13
    vsubpd %ymm13, %ymm6, %ymm13
    vaddpd %ymm5, %ymm13, %ymm13

    vaddpd %ymm12, %ymm7, %ymm7
    vaddpd %ymm13, %ymm7, %ymm7

    vmulpd %ymm9, %ymm7, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7

    vmovupd %ymm7, (%r9)

    addq $32, %r8
    addq $32, %r9
    jmp .vector_loop_\suffix

.vector_done_\suffix:
    # scalar remainder (0..3 elements) using VEX scalar instructions
    movq %r12, %rax
    subq $2, %rax
    andq $3, %rax
    testq %rax, %rax
    jz .scalar_done_\suffix

.scalar_loop_\suffix:
    vmovsd (%r8), %xmm0
    vmovsd -8(%r8), %xmm1
    vmovsd 8(%r8), %xmm2
    vmovsd (%r8,%r10), %xmm3
    vmovsd (%r8,%rsi), %xmm4
    vmovsd (%r8,%r11), %xmm5
    vmovsd (%r8,%rdi), %xmm6

    vmulsd %xmm8, %xmm0, %xmm0
    vsubsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm1, %xmm2, %xmm2

    vmovsd (%r8), %xmm0
    vmulsd %xmm8, %xmm0, %xmm0
    vsubsd %xmm0, %xmm4, %xmm4
    vaddsd %xmm3, %xmm4, %xmm4

    vmovsd (%r8), %xmm0
    vmulsd %xmm8, %xmm0, %xmm0
    vsubsd %xmm0, %xmm6, %xmm6
    vaddsd %xmm5, %xmm6, %xmm6

    vaddsd %xmm4, %xmm2, %xmm2
    vaddsd %xmm6, %xmm2, %xmm2

    vmulsd %xmm9, %xmm2, %xmm2
    vmovsd (%r8), %xmm0
    vaddsd %xmm0, %xmm2, %xmm2

    vmovsd %xmm2, (%r9)

    addq $8, %r8
    addq $8, %r9
    decq %rax
    jnz .scalar_loop_\suffix

.scalar_done_\suffix:
    # increment j
    movq 24(%rsp), %rax
    incq %rax
    movq %rax, 24(%rsp)
    jmp .j_loop_\suffix

.j_loop_done_\suffix:
    # increment i
    movq 16(%rsp), %rax
    incq %rax
    movq %rax, 16(%rsp)
    jmp .i_loop_\suffix

.i_loop_done_\suffix:
.endm

heat3d:
    # Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp            # stack slots: 0:src_i_base, 8:dst_i_base, 16:i_counter, 24:j_counter

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq %rdi, %rbx           # rbx = tsteps
    movq %rsi, %r12           # r12 = n
    movq %rdx, %r14           # r14 = A base
    movq %rcx, %r15           # r15 = B base

    # Load constants into vector and scalar registers
    vbroadcastsd const_2(%rip), %ymm8
    vbroadcastsd const_0_125(%rip), %ymm9
    vmovsd const_2(%rip), %xmm8
    vmovsd const_0_125(%rip), %xmm9

    # stride_j = n * 8
    movq %r12, %rsi
    shlq $3, %rsi

    # stride_i = n * n * 8
    movq %r12, %rdi
    imulq %r12, %rdi
    shlq $3, %rdi

    # Negative strides for up/front accesses
    movq %rsi, %r10
    negq %r10                 # r10 = -stride_j
    movq %rdi, %r11
    negq %r11                 # r11 = -stride_i

    # n_minus_1 = n - 1
    leaq -1(%r12), %r13       # r13 = n-1

    # vector_loop_byte_count = ((n-2)/4) * 32
    movq %r12, %rax
    subq $2, %rax             # n-2
    sarq $2, %rax             # (n-2)/4
    shlq $5, %rax             # *32
    movq %rax, %rbp           # rbp = vector_loop_byte_count

.time_step_loop:
    # Phase 0: src = A, dst = B
    movq %r14, %rdx
    movq %r15, %rcx
    INNER_KERNEL 0

    # Phase 1: swap src and dst (now src = B, dst = A)
    xchgq %rdx, %rcx
    INNER_KERNEL 1

    # Next time step
    decq %rbx
    jnz .time_step_loop

    # Epilogue
    vzeroupper
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size heat3d, .-heat3d
