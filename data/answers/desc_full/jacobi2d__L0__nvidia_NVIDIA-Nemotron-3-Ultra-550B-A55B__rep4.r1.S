.section .rodata
.align 8
const_0_2:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function

.macro DO_PHASE
    # Inputs: %r8 = src, %r9 = dest, %r13 = n, %r14 = row_stride, %r15 = limit_offset, %ymm5 = 0.2
    # Clobbers: %rax, %rcx, %rdx, %rsi, %rdi, %r10, %r11, %ymm0-%ymm4

    # Compute src_limit = src + limit_offset
    lea (%r8,%r15), %rdi

    # Initialize row pointers for i=1
    mov %r8, %r10
    add %r14, %r10
    mov %r8, %r11
    lea (%r8,%r14,2), %rax
    mov %r9, %rcx
    add %r14, %rcx

.row_loop\@:
    cmp %r10, %rdi
    jae .row_loop_end\@

    # Vector loop setup
    mov $8, %rsi
    mov %r14, %rdx
    sub $40, %rdx            # vector_end_offset = row_stride - 40

    # Guard: only enter vector loop if there are at least 4 interior columns (n >= 6)
    cmp $8, %rdx
    jl .vec_loop_end\@

.vec_loop\@:
    vmovupd -8(%r10,%rsi), %ymm0   # v_left
    vmovupd (%r10,%rsi), %ymm1     # v_center
    vmovupd 8(%r10,%rsi), %ymm2    # v_right
    vmovupd (%r11,%rsi), %ymm3     # v_up
    vmovupd (%rax,%rsi), %ymm4     # v_down

    vaddpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm0, %ymm3, %ymm3
    vaddpd %ymm1, %ymm3, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3

    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rsi)

    add $32, %rsi
    cmp %rsi, %rdx
    jge .vec_loop\@

.vec_loop_end\@:

    # Scalar remainder loop
    mov %r14, %rdx
    sub $16, %rdx            # scalar_end_offset = row_stride - 16

.scalar_loop\@:
    cmp %rsi, %rdx
    jg .scalar_loop_end\@

    vmovsd (%r10,%rsi), %xmm0
    vaddsd -8(%r10,%rsi), %xmm0, %xmm0
    vaddsd 8(%r10,%rsi), %xmm0, %xmm0
    vaddsd (%rax,%rsi), %xmm0, %xmm0
    vaddsd (%r11,%rsi), %xmm0, %xmm0
    vmulsd %xmm5, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%rsi)

    add $8, %rsi
    jmp .scalar_loop\@

.scalar_loop_end\@:

    add %r14, %r10
    add %r14, %r11
    add %r14, %rax
    add %r14, %rcx
    jmp .row_loop\@

.row_loop_end\@:
.endm

jacobi2d:
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12
    shl $1, %r12              # total_steps = 2 * tsteps
    mov %rsi, %r13            # n
    mov %rdx, %r8             # src = A
    mov %rcx, %r9             # dest = B

    mov %r13, %r14
    shl $3, %r14              # row_stride = n * 8

    mov %r13, %rax
    dec %rax
    mul %r14                  # rax = (n-1) * row_stride
    mov %rax, %r15            # limit_offset

    vbroadcastsd const_0_2(%rip), %ymm5

.outer_loop:
    DO_PHASE
    xchg %r8, %r9             # swap src and dest
    dec %r12
    jnz .outer_loop

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

.size jacobi2d, .-jacobi2d
