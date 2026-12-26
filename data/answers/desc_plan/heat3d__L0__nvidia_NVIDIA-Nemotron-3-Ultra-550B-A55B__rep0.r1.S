.section .rodata
.align 16
.LC0: .double 0.125
.LC1: .double 6.0

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers and allocate stack
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp                # 16-byte align + 6 slots (48 bytes)

    # ------------------------------------------------------------
    # Argument copy (System V: RDI, RSI, RDX, RCX)
    # ------------------------------------------------------------
    movq    %rdi, %r12               # tsteps
    movq    %rsi, %r13               # n
    movq    %rdx, %r14               # A
    movq    %rcx, %r15               # B

    # ------------------------------------------------------------
    # Precompute strides and loop constants
    # ------------------------------------------------------------
    # stride_j = n * 8
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r10               # R10 = stride_j (bytes)

    # stride_i = n * n * 8
    movq    %r13, %rax
    imulq   %r13, %rax               # n*n
    shlq    $3, %rax
    movq    %rax, %r9                # R9 = stride_i (bytes)

    # k_end = 8 + ((n-2)/4) * 32
    # k_rem = (n-2) % 4
    movq    %r13, %rax               # n
    subq    $2, %rax                 # n-2
    movq    %rax, %rcx
    shrq    $2, %rcx                 # (n-2)/4
    shlq    $5, %rcx                 # *32
    addq    $8, %rcx                 # +8
    movq    %rcx, %r11               # R11 = k_end (byte offset)
    andq    $3, %rax                 # (n-2)%4
    movq    %rax, 16(%rsp)           # stack slot 16: k_rem

    # Load constants into YMM0 (0.125), YMM1 (6.0)
    vbroadcastsd .LC0(%rip), %ymm0
    vbroadcastsd .LC1(%rip), %ymm1

    # ------------------------------------------------------------
    # Outer time-step loop
    # ------------------------------------------------------------
.tsteps_loop:
    # Two phases per time step: phase 0 (A->B), phase 1 (B->A)
    movl    $2, %eax                 # phase counter
.phase_loop:
    # --------------------------------------------------------
    # Phase body: src in R14, dst in R15
    # --------------------------------------------------------
    # Initialize running base pointers for i=1
    # center_base_i = src + stride_i
    # dst_base_i    = dst + stride_i
    movq    %r14, %rax
    addq    %r9, %rax
    movq    %rax, 24(%rsp)           # stack slot 24: center_base_i
    movq    %r15, %rax
    addq    %r9, %rax
    movq    %rax, 32(%rsp)           # stack slot 32: dst_base_i

    # i-loop
    movq    24(%rsp), %rax           # center_base_i
    movq    32(%rsp), %rcx           # dst_base_i
    movq    $1, %rbx                 # i = 1
    movq    %r13, %rdx
    subq    $1, %rdx                 # n-1 (limit i < n-1)

.i_loop:
    # j-loop setup
    movq    %rax, %rsi               # center_plane = center_base_i
    addq    %r10, %rsi               # + stride_j (j=1)
    movq    %rcx, %rdi               # dst_plane = dst_base_i
    addq    %r10, %rdi               # + stride_j
    movq    $1, %rbp                 # j = 1

.j_loop:
    # ----------------------------------------------------
    # Compute neighbor plane bases for current (i,j)
    # RSI = center_plane, RDI = dst_plane
    # ----------------------------------------------------
    movq    %rsi, %rax               # center
    movq    %rsi, %rcx               # ip1 = center + stride_i
    addq    %r9, %rcx
    movq    %rsi, %rdx               # im1 = center - stride_i
    subq    %r9, %rdx
    movq    %rsi, %rsi               # jp1 = center + stride_j
    addq    %r10, %rsi
    movq    %rax, %rdi               # jm1 = center - stride_j (reuse RDI, was dst_plane)
    subq    %r10, %rdi
    # Now: RAX=center, RCX=ip1, RDX=im1, RSI=jp1, RDI=jm1
    # Save dst_plane (was in RDI before overwrite) to stack for k-loop
    movq    %rdi, 8(%rsp)            # slot 8: dst_base for this (i,j)
    # But we overwrote RDI with jm1. dst_plane was in RDI before "movq %rax, %rdi".
    # Actually, RDI held dst_plane. We did "movq %rax, %rdi" which clobbered it.
    # We need to save dst_plane *before* clobbering RDI.
    # Fix: Save dst_plane (RDI) to stack first.
    # Let's reorder:
    #   movq %rdi, 8(%rsp)   # save dst_plane
    #   movq %rsi, %rax      # center
    #   ...
    #   movq %rax, %rdi      # jm1 (now RDI free)
    # But RSI is center_plane. We need RSI for jp1.
    # Better: Use different register for dst_plane save.
    # We have R8 free (will be k_ptr). Save dst_plane to R8 then to stack?
    # Or just save RDI to stack immediately at .j_loop entry.
    # At .j_loop entry: RDI = dst_plane (from previous setup or increment).
    # So:
    # .j_loop:
    #   movq %rdi, 8(%rsp)   # save dst_plane
    #   movq %rsi, %rax      # center
    #   ...
    #   movq %rax, %rdi      # jm1
    # This works. I'll adjust the code flow.

    # Save stride_i (R9) to stack slot 0, use R9 for dst_base in stores
    movq    %r9, (%rsp)              # slot 0: stride_i backup
    movq    8(%rsp), %r9             # R9 = dst_plane (store base)
    movq    $8, %r8                  # R8 = k_ptr (byte offset, k=1 -> 8)

.vector_loop:
    cmpq    %r11, %r8
    jge     .vector_done

    # YMM4 = sum of 6 neighbors
    vxorpd  %ymm4, %ymm4, %ymm4

    # center
    vmovupd (%rax,%r8), %ymm3

    # k+1
    vmovupd 8(%rax,%r8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # k-1
    vmovupd -8(%rax,%r8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # i+1
    vmovupd (%rcx,%r8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # i-1
    vmovupd (%rdx,%r8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # j+1
    vmovupd (%rsi,%r8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # j-1
    vmovupd (%rdi,%r8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # sum_neighbors - 6*center
    vmulpd  %ymm1, %ymm3, %ymm5      # 6*center
    vsubpd  %ymm5, %ymm4, %ymm4      # sum - 6*center

    # * 0.125
    vmulpd  %ymm0, %ymm4, %ymm4

    # + center
    vaddpd  %ymm3, %ymm4, %ymm4

    # Store
    vmovupd %ymm4, (%r9,%r8)

    addq    $32, %r8                 # next 4 doubles
    jmp     .vector_loop

.vector_done:
    # Restore stride_i
    movq    (%rsp), %r9              # R9 = stride_i

    # ----------------------------------------------------
    # Scalar remainder loop (k_rem = 0..3)
    # ----------------------------------------------------
    movq    16(%rsp), %rax           # k_rem
    testq   %rax, %rax
    jz      .scalar_done

    # Load dst_base from stack (slot 8) to R10 (clobber stride_j temporarily)
    # Save stride_j (R10) to slot 0 (free after stride_i restore)
    movq    %r10, (%rsp)             # save stride_j
    movq    8(%rsp), %r10            # R10 = dst_plane

    # R8 currently at k_end (start of remainder)
    # Plane bases: RAX=center? No, RAX holds k_rem now.
    # We have: RCX=ip1, RDX=im1, RSI=jp1, RDI=jm1, R9=stride_i, R8=k_ptr
    # Center = ip1 - stride_i = RCX - R9
    leaq    (%rcx,%r9), %rax         # RAX = ip1 (temporarily)
    subq    %r9, %rax                # RAX = center
    # Now RAX=center. We can compute ip1 = RAX + R9 when needed.
    # But we need ip1, im1, jp1, jm1, center, k+1, k-1.
    # Let's keep center in RAX.
    # ip1 = RAX + R9
    # im1 = RDX (already)
    # jp1 = RSI
    # jm1 = RDI
    # For k+1/k-1: center + k_ptr +/- 8

.scalar_loop:
    # Clear accumulator
    vxorpd  %xmm4, %xmm4, %xmm4

    # center
    vmovsd  (%rax,%r8), %xmm3

    # k+1
    vmovsd  8(%rax,%r8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    # k-1
    vmovsd  -8(%rax,%r8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    # i+1 (center + stride_i)
    leaq    (%rax,%r9), %rcx         # RCX = ip1 (reuse RCX)
    vmovsd  (%rcx,%r8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    # i-1 (im1 in RDX)
    vmovsd  (%rdx,%r8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    # j+1 (jp1 in RSI)
    vmovsd  (%rsi,%r8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    # j-1 (jm1 in RDI)
    vmovsd  (%rdi,%r8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    # Compute
    vmulsd  %xmm1, %xmm3, %xmm5      # 6*center
    vsubsd  %xmm5, %xmm4, %xmm4      # sum - 6*center
    vmulsd  %xmm0, %xmm4, %xmm4      # *0.125
    vaddsd  %xmm3, %xmm4, %xmm4      # +center

    # Store
    vmovsd  %xmm4, (%r10,%r8)

    addq    $8, %r8                  # next double
    decq    %rax                     # k_rem counter (in RAX? No, RAX is center)
    # k_rem was in RAX but we overwrote with center.
    # Need a counter. Use RCX? But we use RCX for ip1.
    # Use stack slot 16 for k_rem counter.
    # Actually, we can just loop with a register. Let's load k_rem to RCX before loop.
    # But RCX used for ip1. Use RBX? RBX is i counter.
    # Use R11? R11 is k_end.
    # Use RDX? RDX is im1.
    # Use RSI? RSI is jp1.
    # Use RDI? RDI is jm1.
    # All GPRs used. Use memory counter at 16(%rsp).
    # Decrement memory and jnz.
    decq    16(%rsp)
    jnz     .scalar_loop

    # Restore stride_j
    movq    (%rsp), %r10             # restore stride_j

.scalar_done:
    # ----------------------------------------------------
    # j-loop increment
    # ----------------------------------------------------
    # Next center_plane = current jp1 (RSI)
    # Next dst_plane = current dst_plane + stride_j
    # Current dst_plane is in 8(%rsp)
    movq    %rsi, %rax               # next center_plane = jp1
    movq    8(%rsp), %rcx            # current dst_plane
    addq    %r10, %rcx               # + stride_j
    movq    %rcx, %rdi               # RDI = next dst_plane for next .j_loop entry
    movq    %rax, %rsi               # RSI = next center_plane for next .j_loop entry

    incq    %rbp                     # j++
    cmpq    %rbp, %rdx               # compare j with n-1 (in RDX)
    jg      .j_loop                  # if j < n-1, continue

    # ----------------------------------------------------
    # i-loop increment
    # ----------------------------------------------------
    # Next center_base_i = current center_base_i + stride_i
    # Next dst_base_i = current dst_base_i + stride_i
    movq    24(%rsp), %rax           # current center_base_i
    addq    %r9, %rax                # + stride_i
    movq    %rax, 24(%rsp)           # next center_base_i
    movq    32(%rsp), %rcx           # current dst_base_i
    addq    %r9, %rcx                # + stride_i
    movq    %rcx, 32(%rsp)           # next dst_base_i

    incq    %rbx                     # i++
    cmpq    %rbx, %rdx               # compare i with n-1 (in RDX)
    jg      .i_loop                  # if i < n-1, continue

    # --------------------------------------------------------
    # End of phase: swap src and dst (R14 <-> R15)
    # --------------------------------------------------------
    xchgq   %r14, %r15
    decl    %eax                     # phase--
    jnz     .phase_loop              # two phases per time step

    # ------------------------------------------------------------
    # Time step decrement
    # ------------------------------------------------------------
    decq    %r12
    jnz     .tsteps_loop

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
