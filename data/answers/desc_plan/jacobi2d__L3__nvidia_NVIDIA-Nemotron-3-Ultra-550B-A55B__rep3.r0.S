.section .rodata
.align 8
const_0_2:
    .double 0.2

.section .text
.align 16
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into callee-saved registers
    movq    %rdi, %r12        # tsteps
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A (base)
    movq    %rcx, %r15        # B (base)

    # stride = n * 8 (bytes per row)
    leaq    (%r13,%r13,3), %rbx   # n * 4
    shlq    $1, %rbx              # *2 = n * 8

    # vec_count = (n-2) / 4
    movq    %r13, %rbp
    subq    $2, %rbp
    cqto
    movq    $4, %rax
    idivq   %rax
    movq    %rax, %rbp            # vec_count in rbp

    # Broadcast constant 0.2 to ymm0
    vbroadcastsd const_0_2(%rip), %ymm0

    # Outer loop over tsteps
outer_loop:
    # Phase 1: src = A (%r14), dst = B (%r15)
    pushq   $phase1_return
    jmp     do_phase

phase1_return:
    # Phase 2: src = B (%r15), dst = A (%r14)
    pushq   $phase2_return
    jmp     do_phase

phase2_return:
    decq    %r12
    jnz     outer_loop

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# ============================================================
# do_phase: common code for one half-step
# On entry: return address on stack
#           %r14 = src base, %r15 = dst base
#           %rbx = stride, %rbp = vec_count, %r13 = n
# ============================================================
do_phase:
    # Initialize row pointers for i = 1
    movq    %r14, %r8           # src_row = src + stride
    addq    %rbx, %r8
    movq    %r14, %r9           # up_row = src
    movq    %r14, %r10          # down_row = src + 2*stride
    addq    %rbx, %r10
    addq    %rbx, %r10
    movq    %r15, %r11          # dst_row = dst + stride
    addq    %rbx, %r11

    # Row loop counter: n-2
    movq    %r13, %rax
    subq    $2, %rax

row_loop:
    # Vector loop over full 4-element chunks
    testq   %rbp, %rbp
    jz      scalar_setup

    # Load first chunk at j=1 (byte offset 8)
    vmovupd (%r8), %ymm1            # left  (j=0..3)
    vmovupd 8(%r8), %ymm2           # center (j=1..4)
    vmovupd 16(%r8), %ymm3          # right (j=2..5)
    vmovupd 8(%r9), %ymm4           # up    (j=1..4)
    vmovupd 8(%r10), %ymm5          # down  (j=1..4)
    movq    $8, %rsi                # running byte offset

    movq    %rbp, %rcx              # vector loop counter

vector_loop:
    # sum = up + center + down + left + right
    vmovapd %ymm4, %ymm6
    vaddpd  %ymm2, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vaddpd  %ymm1, %ymm6, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6

    # multiply by 0.2
    vmulpd  %ymm0, %ymm6, %ymm6

    # store to dst
    vmovupd %ymm6, (%r11,%rsi)

    decq    %rcx
    jz      after_vector_loop

    addq    $32, %rsi

    # Load next vectors
    vmovupd -8(%r8,%rsi), %ymm1     # left
    vmovupd (%r8,%rsi), %ymm2       # center
    vmovupd 8(%r8,%rsi), %ymm3      # right
    vmovupd (%r9,%rsi), %ymm4       # up
    vmovupd (%r10,%rsi), %ymm5      # down

    jmp     vector_loop

after_vector_loop:

scalar_setup:
    # rem = (n-2) & 3
    movq    %r13, %rcx
    subq    $2, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      next_row

    # Starting column j = 1 + 4*vec_count
    movq    %rbp, %rdx
    leaq    1(%rdx,%rdx,2), %rdx    # 1 + 3*vec_count? Wait: 4*vec_count + 1
    # Actually: 4*vec_count = vec_count * 4
    shlq    $2, %rbp                # vec_count * 4
    leaq    1(%rbp), %rdx           # j = 1 + 4*vec_count
    shrq    $2, %rbp                # restore vec_count

scalar_loop:
    # Load scalars
    vmovsd  -8(%r8,%rdx,8), %xmm1   # left
    vmovsd  (%r8,%rdx,8), %xmm2     # center
    vmovsd  8(%r8,%rdx,8), %xmm3    # right
    vmovsd  (%r9,%rdx,8), %xmm4     # up
    vmovsd  (%r10,%rdx,8), %xmm5    # down

    # sum = up + center + down + left + right
    vmovapd %xmm4, %xmm6
    vaddsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vaddsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6

    # multiply by 0.2 (xmm0 holds low 64 bits of 0.2)
    vmulsd  %xmm0, %xmm6, %xmm6

    # store
    vmovsd  %xmm6, (%r11,%rdx,8)

    incq    %rdx
    decq    %rcx
    jnz     scalar_loop

next_row:
    # Advance row pointers by stride
    addq    %rbx, %r8
    addq    %rbx, %r9
    addq    %rbx, %r10
    addq    %rbx, %r11

    decq    %rax
    jnz     row_loop

    # Return to caller (address on stack)
    popq    %rax
    jmp     %rax

.size jacobi2d, .-jacobi2d
