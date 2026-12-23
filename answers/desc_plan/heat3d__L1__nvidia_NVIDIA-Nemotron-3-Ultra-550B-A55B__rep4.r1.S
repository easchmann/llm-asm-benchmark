.section .rodata
.align 32
c_0_125:
    .double 0.125, 0.125, 0.125, 0.125
c_2_0:
    .double 2.0, 2.0, 2.0, 2.0

.section .text
.globl heat3d
.type heat3d, @function

heat3d:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load constants (AVX2 broadcast)
    vmovupd c_0_125(%rip), %ymm0      # 0.125
    vmovupd c_2_0(%rip), %ymm1        # 2.0

    # Save arguments into dedicated registers
    movq %rdi, %r12                   # r12 = tsteps
    movq %rsi, %r13                   # r13 = n
    movq %rdx, %r8                    # r8  = A (src_base for first sweep)
    movq %rcx, %r9                    # r9  = B (dst_base for first sweep)

    # Compute strides in bytes: n8 = n*8, n2_8 = n*n*8
    leaq (,%r13,8), %r14              # r14 = n8
    movq %r13, %r15
    imulq %r13, %r15                  # r15 = n*n
    salq $3, %r15                     # r15 = n2_8 = n*n*8

    # Outer time-step loop
.Ltsteps_loop:
    # Two sweeps per time step: first B from A, then A from B
    movq $2, %rax                     # sweep counter
.Lsweep_loop:
    # ============================================================
    # SWEEP: update dst (r9) from src (r8) over all interior points
    # r8  = src_base, r9 = dst_base
    # r13 = n, r14 = n8, r15 = n2_8
    # ymm0 = 0.125, ymm1 = 2.0
    # ============================================================

    # Initialize i-loop: i = 1 .. n-2  (count = n-2)
    movq %r13, %rbx
    subq $2, %rbx                     # rbx = n-2 (i_count)
    jle .Lend_sweep                   # n>=3 so n-2>=1, but keep check

    # base_i_src = src_base + n2_8 (i=1)
    # base_i_dst = dst_base + n2_8
    leaq (%r8,%r15), %r10             # r10 = base_i_src
    leaq (%r9,%r15), %r11             # r11 = base_i_dst

.Li_loop:
    # Save base_i_src and base_i_dst on stack to free r10,r11 for up/down planes
    pushq %r10
    pushq %r11

    # Load saved bases to compute initial plane pointers
    movq 8(%rsp), %r10                # base_i_src
    movq 0(%rsp), %r11                # base_i_dst

    # plane_src = base_i_src + n8 (j=1)
    # plane_dst = base_i_dst + n8
    leaq (%r10,%r14), %rsi            # rsi = plane_src
    leaq (%r11,%r14), %rdi            # rdi = plane_dst

    # up_plane_base   = base_i_src           (j=0)
    # down_plane_base = base_i_src + 2*n8    (j=2)
    movq %r10, %r10                   # r10 = up_plane_base
    leaq (%r10,%r14,2), %r11          # r11 = down_plane_base

    # Initialize j-loop: j = 1 .. n-2
    movq %r13, %rbp
    subq $2, %rbp                     # rbp = n-2 (j_count)

.Lj_loop:
    # Vector loop over k: process 4 doubles per iteration
    # k = 1 .. n-2, step 4
    movq %r13, %rax
    subq $2, %rax
    shrq $2, %rax                     # rax = num_vec = (n-2)/4
    movq %rax, %rcx                   # rcx = vector loop counter
    testq %rcx, %rcx
    jz .Lscalar_loop                  # skip vector loop if num_vec == 0

    movq $8, %rdx                     # rdx = byte offset for k=1 (8 bytes)

.Lvec_loop:
    # center_addr = plane_src + offset
    leaq (%rsi,%rdx), %rax

    # Load center, left, right (contiguous in k)
    vmovupd (%rax), %ymm2             # center
    vmovupd -8(%rax), %ymm3           # left
    vmovupd 8(%rax), %ymm4            # right

    # Load up, down (using precomputed plane bases + offset)
    vmovupd (%r10,%rdx), %ymm5        # up
    vmovupd (%r11,%rdx), %ymm6        # down

    # Load front, back (plane_src ± n2_8 + offset)
    # front = center_addr - n2_8
    subq %r15, %rax
    vmovupd (%rax), %ymm7             # front
    addq %r15, %rax                   # restore center_addr

    # back = center_addr + n2_8
    addq %r15, %rax
    vmovupd (%rax), %ymm8             # back
    subq %r15, %rax                   # restore center_addr

    # Stencil computation:
    # sum = left + right + up + down + front + back
    vaddpd %ymm3, %ymm4, %ymm9        # ymm9 = left + right
    vaddpd %ymm5, %ymm6, %ymm3        # ymm3 = up + down
    vaddpd %ymm7, %ymm8, %ymm4        # ymm4 = front + back
    vaddpd %ymm3, %ymm4, %ymm3        # ymm3 = up+down+front+back
    vaddpd %ymm9, %ymm3, %ymm9        # ymm9 = left+right+up+down+front+back

    # sum += center * 2.0
    vmulpd %ymm1, %ymm2, %ymm2        # ymm2 = center * 2.0
    vaddpd %ymm2, %ymm9, %ymm9        # ymm9 = sum + 2*center

    # result = sum * 0.125
    vmulpd %ymm0, %ymm9, %ymm9        # ymm9 = result

    # Store to destination plane
    vmovupd %ymm9, (%rdi,%rdx)

    # Next vector chunk
    addq $32, %rdx                    # offset += 4*8
    decq %rcx
    jnz .Lvec_loop

    # ------------------------------------------------------------
    # Scalar remainder loop for k = num_vec*4 + 1 .. n-2
    # ------------------------------------------------------------
.Lscalar_loop:
    # Compute k_start = ((n-2) & ~3) + 1
    movq %r13, %rax
    subq $2, %rax
    andq $-4, %rax                    # round down to multiple of 4
    addq $1, %rax                     # rax = k_start
    movq %r13, %rcx
    subq $1, %rcx                     # rcx = n-1 (k_end = n-2, loop while k <= n-2)
    cmpq %rcx, %rax
    jg .Lend_j_loop                   # no scalar elements

.Lscalar_k_loop:
    # Use rdx as temporary for address calculations
    # center_addr = plane_src + k*8
    leaq (%rsi,%rax,8), %rdx

    # Load center, left, right
    vmovsd (%rdx), %xmm2              # center
    vmovsd -8(%rdx), %xmm3            # left
    vmovsd 8(%rdx), %xmm4             # right

    # Load up, down
    vmovsd (%r10,%rax,8), %xmm5       # up
    vmovsd (%r11,%rax,8), %xmm6       # down

    # Load front: center_addr - n2_8
    subq %r15, %rdx
    vmovsd (%rdx), %xmm7              # front
    addq %r15, %rdx                   # restore center_addr

    # Load back: center_addr + n2_8
    addq %r15, %rdx
    vmovsd (%rdx), %xmm8              # back
    subq %r15, %rdx                   # restore center_addr

    # Scalar stencil computation (using low 64 bits of ymm registers)
    # sum = left + right + up + down + front + back
    vaddsd %xmm3, %xmm4, %xmm9        # xmm9 = left + right
    vaddsd %xmm5, %xmm6, %xmm3        # xmm3 = up + down
    vaddsd %xmm7, %xmm8, %xmm4        # xmm4 = front + back
    vaddsd %xmm3, %xmm4, %xmm3        # xmm3 = up+down+front+back
    vaddsd %xmm9, %xmm3, %xmm9        # xmm9 = left+right+up+down+front+back

    # sum += center * 2.0
    vmulsd %xmm1, %xmm2, %xmm2        # xmm2 = center * 2.0
    vaddsd %xmm2, %xmm9, %xmm9        # xmm9 = sum + 2*center

    # result = sum * 0.125
    vmulsd %xmm0, %xmm9, %xmm9        # xmm9 = result

    # Store to destination plane
    vmovsd %xmm9, (%rdi,%rax,8)

    # Next k
    incq %rax
    cmpq %rcx, %rax
    jle .Lscalar_k_loop

.Lend_j_loop:
    # Advance to next j plane
    addq %r14, %rsi                   # plane_src += n8
    addq %r14, %rdi                   # plane_dst += n8
    addq %r14, %r10                   # up_plane_base += n8
    addq %r14, %r11                   # down_plane_base += n8
    decq %rbp
    jnz .Lj_loop

    # Restore base_i_src and base_i_dst from stack
    popq %r11                         # base_i_dst
    popq %r10                         # base_i_src

    # Advance to next i plane
    addq %r15, %r10                   # base_i_src += n2_8
    addq %r15, %r11                   # base_i_dst += n2_8
    decq %rbx
    jnz .Li_loop

.Lend_sweep:
    # End of sweep, swap src and dst for next sweep
    xchgq %r8, %r9
    decq %rax                         # decrement sweep counter
    jnz .Lsweep_loop

    # Next time step
    decq %r12
    jnz .Ltsteps_loop

    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size heat3d, .-heat3d
