.section .rodata
.align 8
c_0_2:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %rax            # rax = tsteps (outer loop counter)
    movq    %rdx, %r10            # r10 = src base pointer (initially A)
    movq    %rcx, %r11            # r11 = dest base pointer (initially B)

    # Compute row stride in bytes: n * 8
    leaq    (%rsi,%rsi,3), %r8    # r8 = n * 8  (since 8 = 2^3, n*8 = n<<3)

    # Broadcast 0.2 to ymm0 (all four lanes)
    vmovsd  c_0_2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    testq   %rax, %rax
    jz      .L_end

.L_outer_loop:
    movl    $2, %edi              # two phases per time step

.L_phase_loop:
    # --- Phase: compute dest from src ---
    # r10 = src base, r11 = dest base, rsi = n, r8 = row_stride
    # Use rbx for i (row index), r9 for i * row_stride
    movq    $1, %rbx              # i = 1
    movq    %r8, %r9              # offset_i = 1 * row_stride

.L_i_loop:
    # Compute row pointers for this i
    # src_im1 = r10 + r9 - r8
    # src_i   = r10 + r9
    # src_ip1 = r10 + r9 + r8
    # dest_i  = r11 + r9
    leaq    (%r10,%r9,-1), %r12   # r12 = src_im1 (subtract r8 via -1*? Wait: r8 is row_stride, we need -r8.
                                   # Actually leaq (%r10,%r9,-1) doesn't work because scale can't be negative.
                                   # We'll do: leaq -1(%r10,%r9), %r12? No, displacement is constant.
                                   # Better: leaq (%r10,%r9), %r12; subq %r8, %r12.
                                   # But we want to avoid extra instructions. Let's use:
                                   # leaq (%r10,%r9), %r12; subq %r8, %r12.
                                   # However, we can compute with leaq using base + index + disp.
                                   # disp can be negative constant, but r8 is register. So we must use sub.
                                   # We'll do it with leaq and sub.
    leaq    (%r10,%r9), %r12
    subq    %r8, %r12             # r12 = src_im1
    leaq    (%r10,%r9), %r13      # r13 = src_i
    leaq    (%r10,%r9), %r14
    addq    %r8, %r14             # r14 = src_ip1
    leaq    (%r11,%r9), %r15      # r15 = dest_i

    # Vectorized inner loop over j (step 4)
    movq    $1, %rcx              # j = 1
    leaq    -5(%rsi), %rdx        # rdx = n - 5 (vector loop limit)
    cmpq    %rdx, %rcx
    jg      .L_scalar_loop        # skip vector loop if n < 6

.L_vec_loop:
    # Load 5 vectors (top, center_j-1, center_j, center_j+1, bottom)
    vmovupd (%r12,%rcx,8), %ymm1          # top row at j
    vmovupd -8(%r13,%rcx,8), %ymm2        # center row at j-1
    vmovupd (%r13,%rcx,8), %ymm3          # center row at j
    vmovupd 8(%r13,%rcx,8), %ymm4         # center row at j+1
    vmovupd (%r14,%rcx,8), %ymm5          # bottom row at j

    # Sum all five vectors
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    # Multiply by 0.2
    vmulpd  %ymm0, %ymm1, %ymm1

    # Store result
    vmovupd %ymm1, (%r15,%rcx,8)

    # Next j (step 4)
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jle     .L_vec_loop

.L_scalar_loop:
    # Scalar remainder loop for j from rcx to n-2
    leaq    -2(%rsi), %rdx        # rdx = n - 2 (max j)
    cmpq    %rdx, %rcx
    jg      .L_i_loop_next        # no scalar iterations

.L_scalar_loop_body:
    # Load five doubles
    vmovsd  (%r12,%rcx,8), %xmm1          # top
    vmovsd  -8(%r13,%rcx,8), %xmm2        # center j-1
    vmovsd  (%r13,%rcx,8), %xmm3          # center j
    vmovsd  8(%r13,%rcx,8), %xmm4         # center j+1
    vmovsd  (%r14,%rcx,8), %xmm5          # bottom

    # Sum
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1

    # Multiply by 0.2 (xmm0 holds 0.2 in low 64 bits)
    vmulsd  %xmm0, %xmm1, %xmm1

    # Store
    vmovsd  %xmm1, (%r15,%rcx,8)

    incq    %rcx
    cmpq    %rdx, %rcx
    jle     .L_scalar_loop_body

.L_i_loop_next:
    # Next i
    incq    %rbx
    addq    %r8, %r9              # offset_i += row_stride
    leaq    -2(%rsi), %rdx        # rdx = n - 2 (max i)
    cmpq    %rdx, %rbx
    jle     .L_i_loop

    # Phase done, swap src and dest for next phase
    jmp     .L_phase_continue

.L_phase_continue:
    xchgq   %r10, %r11            # swap src and dest
    decl    %edi
    jnz     .L_phase_loop

    decq    %rax
    jnz     .L_outer_loop

.L_end:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
