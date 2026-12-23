.section .rodata
.align 16
.LC0:
    .double 0.25
.LC1:
    .double 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $96, %rsp            # 96 bytes for local stack frame (16-byte aligned)

    # Move arguments to callee-saved registers
    mov %rdi, %r12           # tsteps
    mov %rsi, %r15           # n
    mov %rdx, %r13           # base_A
    mov %rcx, %r14           # base_B

    # Compute n_interior = n - 2
    sub $2, %r15             # r15 = n_interior

    # Compute stride_j = n * 8
    mov %r15, %rax
    add $2, %rax             # rax = n
    mov %rax, %rcx           # keep n in rcx
    shl $3, %rax             # rax = n * 8
    mov %rax, %rbp           # stride_j

    # Compute stride_i = n * stride_j = n * n * 8
    imul %rcx, %rax          # rax = n * stride_j
    mov %rax, %rbx           # stride_i

    # Compute num_vectors = n_interior / 4, remainder = n_interior % 4
    mov %r15, %rax
    mov %rax, %rcx
    shr $2, %rcx
    mov %rcx, 40(%rsp)       # num_vectors
    and $3, %rax
    mov %rax, 48(%rsp)       # remainder

    # Load constants 0.25 and 0.125 into ymm0, ymm1
    vbroadcastsd .LC0(%rip), %ymm0
    vbroadcastsd .LC1(%rip), %ymm1

    # Outer tsteps loop
.Ltsteps_loop:
    # Set up for two passes: pass 1 (A->B), pass 2 (B->A)
    mov %r13, %r8            # src_base = A
    mov %r14, %r9            # dst_base = B
    mov $2, 88(%rsp)         # pass counter (at offset 88)

.Lpass_loop:
    # Save src_base and dst_base for this pass
    mov %r8, 72(%rsp)        # save src_base
    mov %r9, 80(%rsp)        # save dst_base

    # --- PASS CODE START ---
    # r8 = src_base (saved at 72), r9 = dst_base (saved at 80)
    # We will use r8 as dst_row inside j-loop.

    # Initialize dst_i_base = dst_base + stride_i (for i=1)
    mov %r9, %rax
    add %rbx, %rax
    mov %rax, 0(%rsp)        # dst_i_base

    # Initialize src slices for i=1
    mov %r8, %r11            # src_i_base = src_base
    add %rbx, %r11           # + stride_i
    mov %r8, %rsi            # src_i-1_base = src_base
    mov %r8, %rdi
    add %rbx, %rdi           # src_i+1_base = src_base + stride_i
    add %rbx, %rdi           # + 2*stride_i

    # i-loop (1 .. n_interior)
    mov $1, %r10             # i = 1
.Li_loop:
    # Save base pointers for i-1 and i+1 slices (will be overwritten in j-loop)
    mov %rsi, 8(%rsp)        # save src_i-1_base
    mov %rdi, 16(%rsp)       # save src_i+1_base

    # Set up row pointers for j=1
    mov %r11, %rax
    add %rbp, %rax                   # src_center_row = src_i_base + stride_j (j=1)
    mov %r11, %rdx                   # src_up_row = src_i_base (j=0)
    lea (%r11,%rbp,2), %rcx          # src_down_row = src_i_base + 2*stride_j (j=2)
    lea (8(%rsp),%rbp), %rsi         # src_front_row = src_i-1_base + stride_j
    lea (16(%rsp),%rbp), %rdi        # src_back_row = src_i+1_base + stride_j
    mov 0(%rsp), %r8
    add %rbp, %r8                    # dst_row = dst_i_base + stride_j

    # j-loop (1 .. n_interior)
    mov $1, %rcx                     # j = 1
.Lj_loop:
    # Save j and i counters
    mov %rcx, 56(%rsp)
    mov %r10, 64(%rsp)

    # Vectorized k-loop
    mov 40(%rsp), %rcx               # num_vectors
    test %rcx, %rcx
    jz .Lvector_done
    mov $8, %r10                     # k_offset = 8 (k=1)

.Lvector_loop:
    # Load 4 doubles from each neighbor
    vmovupd (%rax,%r10), %ymm2               # center
    vmovupd -8(%rax,%r10), %ymm3             # left
    vmovupd 8(%rax,%r10), %ymm4              # right
    vmovupd (%rdx,%r10), %ymm5               # up
    vmovupd (%rcx,%r10), %ymm6               # down
    vmovupd (%rsi,%r10), %ymm7               # front
    vmovupd (%rdi,%r10), %ymm8               # back

    # sum_neighbors = left+right+up+down+front+back
    vaddpd %ymm3, %ymm4, %ymm9
    vaddpd %ymm5, %ymm6, %ymm10
    vaddpd %ymm9, %ymm10, %ymm9
    vaddpd %ymm7, %ymm8, %ymm10
    vaddpd %ymm9, %ymm10, %ymm9

    # result = 0.25*center + 0.125*sum_neighbors
    vmulpd %ymm1, %ymm9, %ymm9               # 0.125 * sum_neighbors
    vmulpd %ymm0, %ymm2, %ymm10              # 0.25 * center
    vaddpd %ymm9, %ymm10, %ymm10             # result

    vmovupd %ymm10, (%r8,%r10)               # store to dst_row

    add $32, %r10                            # k_offset += 4*8
    dec %rcx
    jnz .Lvector_loop

.Lvector_done:
    # Scalar remainder loop
    mov 48(%rsp), %rcx               # remainder
    test %rcx, %rcx
    jz .Lremainder_done
.Lscalar_loop:
    vmovsd (%rax,%r10), %xmm2
    vmovsd -8(%rax,%r10), %xmm3
    vmovsd 8(%rax,%r10), %xmm4
    vmovsd (%rdx,%r10), %xmm5
    vmovsd (%rcx,%r10), %xmm6
    vmovsd (%rsi,%r10), %xmm7
    vmovsd (%rdi,%r10), %xmm8

    vaddsd %xmm3, %xmm4, %xmm9
    vaddsd %xmm5, %xmm6, %xmm10
    vaddsd %xmm9, %xmm10, %xmm9
    vaddsd %xmm7, %xmm8, %xmm10
    vaddsd %xmm9, %xmm10, %xmm9
    vmulsd %xmm1, %xmm9, %xmm9
    vmulsd %xmm0, %xmm2, %xmm10
    vaddsd %xmm9, %xmm10, %xmm10

    vmovsd %xmm10, (%r8,%r10)

    add $8, %r10
    dec %rcx
    jnz .Lscalar_loop
.Lremainder_done:

    # Restore j and i counters
    mov 56(%rsp), %rcx
    mov 64(%rsp), %r10

    # Update row pointers for next j
    add %rbp, %rax
    add %rbp, %rdx
    add %rbp, %rcx
    add %rbp, %rsi
    add %rbp, %rdi
    add %rbp, %r8

    inc %rcx
    cmp %r15, %rcx                   # n_interior
    jle .Lj_loop

    # Update i-slice bases for next i
    add %rbx, %r11
    mov 8(%rsp), %rsi
    add %rbx, %rsi
    mov 16(%rsp), %rdi
    add %rbx, %rdi
    add %rbx, 0(%rsp)                # dst_i_base += stride_i

    inc %r10
    cmp %r15, %r10
    jle .Li_loop
    # --- PASS CODE END ---

    # Swap src and dst for next pass
    mov 72(%rsp), %r8
    mov 80(%rsp), %r9
    xchg %r8, %r9
    decq 88(%rsp)
    jnz .Lpass_loop

    # Next tstep
    dec %r12
    jnz .Ltsteps_loop

    # Epilogue
    vzeroupper
    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size heat3d, .-heat3d
