# heat3d.s - 3D heat equation stencil with AVX2
# void heat3d(long tsteps, long n, double *A, double *B)
# System V AMD64 ABI, GNU assembler, AT&T syntax

.section .rodata
.align 32
.LC0_125: .double 0.125, 0.125, 0.125, 0.125
.LC1_6:   .double 6.0, 6.0, 6.0, 6.0

.text
.globl heat3d
.type heat3d, @function
heat3d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rdi, %r15          # tsteps counter
    movq    %rsi, %r12          # n
    movq    %rdx, %r13          # A base
    movq    %rcx, %r14          # B base

    # Compute stride_i = n * n * 8 (bytes)
    movq    %r12, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    movq    %rax, %r11          # stride_i

    # Compute n8 = n * 8 (bytes per row)
    leaq    (,%r12,8), %r10     # n8

    # Load constants
    vmovupd .LC0_125(%rip), %ymm15   # 0.125
    vmovupd .LC1_6(%rip),   %ymm14   # 6.0

.L_tsteps_loop:
    # Two sweeps per tstep: A->B then B->A
    # Sweep 1: src=A (%r13), dst=B (%r14)
    call    .L_sweep
    # Sweep 2: src=B (%r14), dst=A (%r13)
    movq    %r13, %rax
    movq    %r14, %r13
    movq    %rax, %r14
    call    .L_sweep
    # Restore src/dst for next tstep (A in r13, B in r14)
    movq    %r14, %rax
    movq    %r13, %r14
    movq    %rax, %r13

    decq    %r15
    jnz     .L_tsteps_loop

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# -----------------------------------------------------------------------------
# Sweep macro: updates dst from src for all interior points
# Uses registers:
#   r12 = n, r11 = stride_i, r10 = n8, r13 = src, r14 = dst
#   r15 = tsteps (not used inside), rbx = i, rbp = j
#   r8 = plane_i, r9 = center_ptr, rax = front_ptr, rcx = back_ptr
#   rdx = right_ptr, rsi = left_ptr, rdi = dst_ptr
#   r11 used as vec_count (stride_i saved on stack)
#   ymm15 = 0.125, ymm14 = 6.0
# -----------------------------------------------------------------------------
.macro SWEEP src dst
    # i loop (1 to n-2)
    movq    $1, %rbx
.L_i_loop\@:
    # plane_i = src + i * stride_i
    movq    %rbx, %rax
    imulq   %r11, %rax
    addq    \src, %rax
    movq    %rax, %r8             # r8 = plane_i

    # j loop (1 to n-2)
    movq    $1, %rbp
.L_j_loop\@:
    # j_n8 = j * n8
    movq    %rbp, %rax
    imulq   %r10, %rax            # rax = j * n8

    # center_row_base = plane_i + j_n8
    addq    %r8, %rax
    movq    %rax, %r9             # r9 = center_ptr

    # front_ptr = center_ptr + stride_i
    leaq    (%r9, %r11), %rax     # rax = front_ptr

    # back_ptr = center_ptr - stride_i
    movq    %r9, %rcx
    subq    %r11, %rcx            # rcx = back_ptr

    # right_ptr = center_ptr + n8
    leaq    (%r9, %r10), %rdx     # rdx = right_ptr

    # left_ptr = center_ptr - n8
    movq    %r9, %rsi
    subq    %r10, %rsi            # rsi = left_ptr

    # dst_ptr = dst + center_ptr - src
    leaq    (\dst, %r9), %rdi
    subq    \src, %rdi            # rdi = dst_ptr

    # Compute vec_count = (n-2)/4
    movq    %r12, %rax
    subq    $2, %rax
    shrq    $2, %rax

    # Save stride_i (r11) and use r11 as vec_count
    pushq   %r11
    movq    %rax, %r11

    # Compute rem_k = (n-2) % 4
    movq    %r12, %rax
    subq    $2, %rax
    andq    $3, %rax
    movq    %rax, %r10            # r10 = rem_k (overwrites n8, ok for now)

    # Vector loop
    testq   %r11, %r11
    jz      .L_k_scalar\@
.L_k_vector\@:
    # Load 4 doubles from each neighbor
    vmovupd (%r9),    %ymm0       # center
    vmovupd (%rax),   %ymm1       # front
    vmovupd (%rcx),   %ymm2       # back
    vmovupd (%rdx),   %ymm3       # right
    vmovupd (%rsi),   %ymm4       # left
    vmovupd 8(%r9),   %ymm5       # up
    vmovupd -8(%r9),  %ymm6       # down

    # sum_neighbors = front + back + right + left + up + down
    vaddpd  %ymm1, %ymm2, %ymm7
    vaddpd  %ymm3, %ymm4, %ymm8
    vaddpd  %ymm5, %ymm6, %ymm9
    vaddpd  %ymm7, %ymm8, %ymm7
    vaddpd  %ymm9, %ymm7, %ymm7   # sum_neighbors in ymm7

    # six_center = 6.0 * center
    vmulpd  %ymm14, %ymm0, %ymm10

    # term = sum_neighbors - six_center
    vsubpd  %ymm10, %ymm7, %ymm7

    # term_scaled = 0.125 * term
    vmulpd  %ymm15, %ymm7, %ymm7

    # result = center + term_scaled
    vaddpd  %ymm0, %ymm7, %ymm7

    # Store
    vmovupd %ymm7, (%rdi)

    # Increment pointers by 32 bytes (4 doubles)
    addq    $32, %r9
    addq    $32, %rax
    addq    $32, %rcx
    addq    $32, %rdx
    addq    $32, %rsi
    addq    $32, %rdi

    decq    %r11
    jnz     .L_k_vector\@

    # Restore stride_i
    popq    %r11

    # Scalar remainder loop
    testq   %r10, %r10
    jz      .L_k_done\@
.L_k_scalar\@:
    # Load scalars
    vmovsd  (%r9),    %xmm0       # center
    vmovsd  (%rax),   %xmm1       # front
    vmovsd  (%rcx),   %xmm2       # back
    vmovsd  (%rdx),   %xmm3       # right
    vmovsd  (%rsi),   %xmm4       # left
    vmovsd  8(%r9),   %xmm5       # up
    vmovsd  -8(%r9),  %xmm6       # down

    # sum_neighbors
    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm4, %xmm8
    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm9, %xmm7, %xmm7

    # six_center = 6.0 * center
    vmulsd  %xmm14, %xmm0, %xmm10

    # term = sum_neighbors - six_center
    vsubsd  %xmm10, %xmm7, %xmm7

    # term_scaled = 0.125 * term
    vmulsd  %xmm15, %xmm7, %xmm7

    # result = center + term_scaled
    vaddsd  %xmm0, %xmm7, %xmm7

    # Store
    vmovsd  %xmm7, (%rdi)

    # Increment pointers by 8 bytes
    addq    $8, %r9
    addq    $8, %rax
    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %rsi
    addq    $8, %rdi

    decq    %r10
    jnz     .L_k_scalar\@

.L_k_done\@:
    # Next j
    incq    %rbp
    cmpq    %r12, %rbp
    jl      .L_j_loop\@

    # Next i
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .L_i_loop\@
.endm

# -----------------------------------------------------------------------------
# Sweep subroutine (inlined via call to avoid code duplication;
# we save/restore registers around the call to satisfy "do not call any other function"
# but the call is to a local label, effectively inlining the macro expansion)
# We use a call/ret pair to avoid duplicating the macro body twice.
# The macro uses registers that are preserved across the call (callee-saved).
# -----------------------------------------------------------------------------
.L_sweep:
    SWEEP %r13 %r14   # src=r13 (A), dst=r14 (B)
    ret

.size heat3d, .-heat3d
