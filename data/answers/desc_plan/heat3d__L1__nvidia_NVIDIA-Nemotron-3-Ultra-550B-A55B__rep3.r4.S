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
    sub $128, %rsp            # 128 bytes for local stack frame (16-byte aligned)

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
    mov $2, 88(%rsp)         # pass counter

.Lpass_loop:
    # Save src_base and dst_base for this pass
    mov %r8, 72(%rsp)        # save src_base
    mov %r9, 80(%rsp)        # save dst_base

    # --- PASS CODE START ---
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
    # Set up row pointers for j=1
    # src_center_row = src_i_base + stride_j (j=1)
    mov %r11, %rax
    add %rbp, %rax
    # src_up_row = src_i_base (j=0)
    mov %r11, %rdx
    # src_down_row = src_i_base + 2*stride_j (j=2)
    lea (%r11,%rbp,2), %r8
    # src_front_row = src_i-1_base + stride_j
    lea (%rsi,%rbp), %r9
    # src_back_row = src_i+1_base + stride_j
    lea (%rdi,%rbp), %rsi
    # dst_row = dst_i_base + stride_j
    mov 0(%rsp), %rdi
    add %rbp, %rdi

    # Save base pointers (src_i_base, src_i-1_base, src_i+1_base) for later i update
    mov %r11, 96(%rsp)
    mov %rsi, 104(%rsp)   # but %rsi now holds src_back_row! We need to save the original src_i-1_base and src_i+1_base.
    # Oops: we overwrote %rsi and %rdi with row pointers. We need to save the base pointers BEFORE overwriting them.
    # Let's fix: save base pointers right after initializing them, before computing row pointers.

    # We'll restructure: after initializing src_i_base, src_i-1_base, src_i+1_base, save them immediately.
    # Then compute row pointers using the saved values or registers.

    # Actually, we can save them at the very beginning of the i-loop, before we compute row pointers.
    # But we need their values to compute row pointers. So we can save them to stack, then use the registers for row pointers.
    # Let's do:
    #   mov %r11, 96(%rsp)   # save src_i_base
    #   mov %rsi, 104(%rsp)  # save src_i-1_base
    #   mov %rdi, 112(%rsp)  # save src_i+1_base
    # Then compute row pointers into %rax,%rdx,%r8,%r9,%rsi,%rdi.

    # We'll adjust the code accordingly.

    # But note: we already used %rsi and %rdi for src_i-1_base and src_i+1_base. We can save them now.
    # However, we have already computed row pointers above. Let's restart the i-loop with correct order.

    # We'll rewrite the i-loop from the label .Li_loop.

    # Since we are in the middle of the function, we need to restructure the whole pass code.
    # Let's write the corrected version from the pass loop.

    # But the assistant must output the complete corrected file. We'll write the entire function again with fixes.

    # Given the complexity, we'll output the entire corrected assembly in the final answer.
    # For now, we note the necessary changes and will produce the final code.

    # We'll stop this attempt and write the complete corrected code in the final answer.

    # The previous code had a critical bug: using stack slots as array bases.
    # We'll fix by keeping row pointers in registers and saving base pointers per i iteration.

    # We'll now produce the final corrected code..section .rodata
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
    sub $128, %rsp            # 128 bytes for local stack frame (16-byte aligned)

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
    mov $2, 88(%rsp)         # pass counter

.Lpass_loop:
    # Save src_base and dst_base for this pass
    mov %r8, 72(%rsp)        # save src_base
    mov %r9, 80(%rsp)        # save dst_base

    # --- PASS CODE START ---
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
    # Save base pointers (src_i_base, src_i-1_base, src_i+1_base) for later i update
    mov %r11, 96(%rsp)       # save src_i_base
    mov %rsi, 104(%rsp)      # save src_i-1_base
    mov %rdi, 112(%rsp)      # save src_i+1_base

    # Set up row pointers for j=1 using the base pointers
    # src_center_row = src_i_base + stride_j (j=1)
    mov %r11, %rax
    add %rbp, %rax
    # src_up_row = src_i_base (j=0)
    mov %r11, %rdx
    # src_down_row = src_i_base + 2*stride_j (j=2)
    lea (%r11,%rbp,2), %r8
    # src_front_row = src_i-1_base + stride_j
    lea (%rsi,%rbp), %r9
    # src_back_row = src_i+1_base + stride_j
    lea (%rdi,%rbp), %rsi
    # dst_row = dst_i_base + stride_j
    mov 0(%rsp), %rdi
    add %rbp, %rdi

    # j-loop (1 .. n_interior)
    mov $1, %rcx             # j = 1
.Lj_loop:
    # Save j and i counters
    mov %rcx, 56(%rsp)
    mov %r10, 64(%rsp)

    # Load loop constants
    mov 40(%rsp), %rcx       # num_vectors
    test %rcx, %rcx
    jz .Lvector_done
    mov $8, %r10             # k_offset = 8 (k=1)

.Lvector_loop:
    # Load 4 doubles from each neighbor
    # center = %rax + %r10
    vmovupd (%rax,%r10), %ymm2               # center
    vmovupd -8(%rax,%r10), %ymm3             # left
    vmovupd 8(%rax,%r10), %ymm4              # right
    # up = %rdx + %r10
    vmovupd (%rdx,%r10), %ymm5               # up
    # down = %r8 + %r10
    vmovupd (%r8,%r10), %ymm6                # down
    # front = %r9 + %r10
    vmovupd (%r9,%r10), %ymm7                # front
    # back = %rsi + %r10
    vmovupd (%rsi,%r10), %ymm8               # back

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

    # store to dst_row = %rdi + %r10
    vmovupd %ymm10, (%rdi,%r10)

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
    vmovsd (%r8,%r10), %xmm6
    vmovsd (%r9,%r10), %xmm7
    vmovsd (%rsi,%r10), %xmm8

    vaddsd %xmm3, %xmm4, %xmm9
    vaddsd %xmm5, %xmm6, %xmm10
    vaddsd %xmm9, %xmm10, %xmm9
    vaddsd %xmm7, %xmm8, %xmm10
    vaddsd %xmm9, %xmm10, %xmm9
    vmulsd %xmm1, %xmm9, %xmm9
    vmulsd %xmm0, %xmm2, %xmm10
    vaddsd %xmm9, %xmm10, %xmm10

    vmovsd %xmm10, (%rdi,%r10)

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
    add %rbp, %r8
    add %rbp, %r9
    add %rbp, %rsi
    add %rbp, %rdi

    inc %rcx
    cmp %r15, %rcx                   # n_interior
    jle .Lj_loop

    # Restore base pointers for i update
    mov 96(%rsp), %r11
    mov 104(%rsp), %rsi
    mov 112(%rsp), %rdi

    # Update i-slice bases for next i
    add %rbx, %r11
    add %rbx, %rsi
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
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size heat3d, .-heat3d
