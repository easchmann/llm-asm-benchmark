    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save the original stack pointer for accessing arguments
    movq  %rsp, %rbp
    
    # Save size parameters in callee-saved registers
    movq  %rdi, %r12          # ni
    movq  %rsi, %r13          # nj
    movq  %rdx, %r14          # nk
    movq  %rcx, %r15          # nl
    
    # Save pointers to callee-saved registers or on stack
    # Need to save: tmp, A, B, C, D
    
    # Stack layout after 6 pushes (48 bytes) + rbp
    # Entry stack (before pushes):
    #   [rsp] = return address
    #   [rsp+8] = B
    #   [rsp+16] = C
    #   [rsp+24] = D
    # After 6 pushes, rsp points to original rsp-48
    
    movq  %r8, %rbx           # tmp
    movq  %r9, %rax           # save A temporarily, store on stack later
    
    # Store A on stack (we need to free up registers)
    pushq %rax                # A
    # Now stack: [rsp]=A, [rsp+8]=tmp(rbx), then 6 saved regs, then return addr
    
    # Get B, C, D from stack
    # After pushing A, and 6 regs = 7 pushes = 56 bytes
    movq  8(%rbp), %rax       # original [rbp+8] = B
    pushq %rax                # save B on stack
    
    movq  16(%rbp), %rax      # original [rbp+16] = C
    pushq %rax                # save C on stack
    
    movq  24(%rbp), %rax      # original [rbp+24] = D
    pushq %rax                # save D on stack
    
    # Now stack layout (from rsp):
    #   [rsp] = D
    #   [rsp+8] = C
    #   [rsp+16] = B
    #   [rsp+24] = A
    #   [rsp+32] = tmp (wait, actually rbx still has tmp)
    # Actually let me rearrange - let's keep it simpler
    # We'll use:
    #   rbx = tmp
    #   rbp = A (save stack pointer to rbp first)
    
    # Let me rethink this - we need to preserve the stack pointer
    # Let me use a different approach: keep pointers in caller-saved regs
    # but be very careful about when we overwrite them.
    
    # Let me start over with a cleaner approach
    
    # Restore the original parameter order
    # We have already:
    #   r12 = ni
    #   r13 = nj
    #   r14 = nk
    #   r15 = nl
    #   xmm0 = alpha
    #   xmm1 = beta
    # Need to restore tmp, A, B, C, D from original stack
    
    # Let me pop and save to registers properly
    # First, pop D, C, B, A from where we pushed them
    # Wait - I've confused the stack layout
    
    # Let me just start fresh with a simpler approach
    # We'll store all pointers on the stack and reload them as needed
    
    # Reset stack to right after the 6 pushes
    movq  %rbp, %rsp          # restore rsp to after 6 pushes
    
    # Now we have:
    # stack: [rsp] = return addr, [rsp+8] = B, [rsp+16] = C, [rsp+24] = D
    # We need to save A, tmp somewhere
    # Let's allocate some local space
    
    subq  $64, %rsp           # allocate 64 bytes for locals
    
    # Local variable offsets (from rsp):
    #   0(%rsp)  = A
    #   8(%rsp)  = tmp
    #   16(%rsp) = B
    #   24(%rsp) = C
    #   32(%rsp) = D
    
    movq  %r9, 0(%rsp)        # store A
    movq  %r8, 8(%rsp)        # store tmp
    movq  72(%rsp), %rax      # B was at original stack 8(%rsp) + 64 local = 72
    movq  %rax, 16(%rsp)      # store B
    movq  80(%rsp), %rax      # C was at original stack 16(%rsp) + 64 local = 80
    movq  %rax, 24(%rsp)      # store C
    movq  88(%rsp), %rax      # D was at original stack 24(%rsp) + 64 local = 88
    movq  %rax, 32(%rsp)      # store D
    
    # Phase 1: Zero tmp (ni*nj doubles)
    movq  %r12, %rax
    imulq %r13, %rax          # rax = ni*nj
    movq  %rax, %rcx          # rcx = count
    movq  8(%rsp), %rdi       # rdi = tmp
    vxorpd %ymm0, %ymm0, %ymm0 # ymm0 = 0
    
    # Zero vectorized
    xorq  %rsi, %rsi
.zero_loop_vec:
    cmpq  $4, %rcx
    jl    .zero_loop_scalar
    vmovupd %ymm0, (%rdi)
    addq  $32, %rdi
    subq  $4, %rcx
    jmp   .zero_loop_vec
.zero_loop_scalar:
    testq %rcx, %rcx
    jz    .zero_done
    movq  $0, (%rdi)
    addq  $8, %rdi
    decq  %rcx
    jmp   .zero_loop_scalar
.zero_done:

    # Phase 2: tmp = alpha*A*B
    # Load pointers from stack into registers we'll use
    movq  0(%rsp), %r9        # r9 = A
    movq  16(%rsp), %r10      # r10 = B
    movq  8(%rsp), %r8        # r8 = tmp
    
    xorq  %rbx, %rbx          # i = 0
.outer_i:
    cmpq  %r12, %rbx
    jge   .phase2_done
    
    xorq  %rbp, %rbp          # k = 0
.inner_k:
    cmpq  %r14, %rbp
    jge   .outer_i_end
    
    # Compute A[i][k] = r9 + (i*nk + k)*8
    movq  %rbx, %rax
    imulq %r14, %rax
    addq  %rbp, %rax
    vmovsd (%r9,%rax,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2  # a_ik = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2   # broadcast a_ik to 4 lanes
    
    # tmp row = r8 + i*nj*8
    movq  %rbx, %rax
    imulq %r13, %rax
    leaq  (%r8,%rax,8), %rsi    # rsi = tmp[i]
    
    # B row = r10 + k*nj*8
    movq  %rbp, %rax
    imulq %r13, %rax
    leaq  (%r10,%rax,8), %rdi   # rdi = B[k]
    
    # j loop
    xorq  %rcx, %rcx            # j = 0
.vector_j_loop:
    cmpq  %r13, %rcx
    jge   .vector_j_done
    # Check if 4 left
    movq  %r13, %rax
    subq  %rcx, %rax
    cmpq  $4, %rax
    jl    .scalar_j_loop
    
    vmovupd (%rdi,%rcx,8), %ymm3
    vmovupd (%rsi,%rcx,8), %ymm4
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%rcx,8)
    addq  $4, %rcx
    jmp   .vector_j_loop

.vector_j_done:
    jmp   .scalar_j_done

.scalar_j_loop:
    cmpq  %r13, %rcx
    jge   .scalar_j_done
    vmovsd (%rdi,%rcx,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vmovsd (%rsi,%rcx,8), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rsi,%rcx,8)
    incq  %rcx
    jmp   .scalar_j_loop
.scalar_j_done:
    incq  %rbp
    jmp   .inner_k

.outer_i_end:
    incq  %rbx
    jmp   .outer_i

.phase2_done:

    # Phase 3: scale D by beta
    movq  32(%rsp), %rdx       # rdx = D
    movq  %r15, %r11           # r11 = nl
    
    # beta is already in xmm1 (broadcast it)
    vbroadcastsd %xmm1, %ymm1   # broadcast beta to all lanes
    
    xorq  %rbx, %rbx           # i = 0
.scale_i_loop:
    cmpq  %r12, %rbx
    jge   .scale_done
    
    movq  %rbx, %rax
    imulq %r11, %rax           # i*nl
    leaq  (%rdx,%rax,8), %rsi  # rsi = D[i]
    
    xorq  %rcx, %rcx           # l = 0
.scale_l_vec:
    cmpq  %r11, %rcx
    jge   .scale_l_vec_done
    movq  %r11, %rax
    subq  %rcx, %rax
    cmpq  $4, %rax
    jl    .scale_l_scalar
    
    vmovupd (%rsi,%rcx,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi,%rcx,8)
    addq  $4, %rcx
    jmp   .scale_l_vec
.scale_l_vec_done:
    jmp   .scale_l_scalar_done

.scale_l_scalar:
    cmpq  %r11, %rcx
    jge   .scale_l_scalar_done
    vmovsd (%rsi,%rcx,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, (%rsi,%rcx,8)
    incq  %rcx
    jmp   .scale_l_scalar
.scale_l_scalar_done:
    incq  %rbx
    jmp   .scale_i_loop
.scale_done:

    # Phase 4: D += tmp*C
    # Reload pointers
    movq  8(%rsp), %r8         # tmp
    movq  24(%rsp), %r11       # C
    movq  32(%rsp), %rdx       # D
    
    xorq  %rbx, %rbx           # i = 0
.dgemm_i_loop:
    cmpq  %r12, %rbx
    jge   .done
    
    # tmp row
    movq  %rbx, %rax
    imulq %r13, %rax
    leaq  (%r8,%rax,8), %rsi   # rsi = tmp[i]
    
    # D row
    movq  %rbx, %rax
    imulq %r15, %rax
    leaq  (%rdx,%rax,8), %rdi  # rdi = D[i]
    
    xorq  %rbp, %rbp           # j = 0
.dgemm_j_loop:
    cmpq  %r13, %rbp
    jge   .dgemm_i_end
    
    vmovsd (%rsi,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2   # tmp_ij broadcast
    
    # C row
    movq  %rbp, %rax
    imulq %r15, %rax
    leaq  (%r11,%rax,8), %rcx   # rcx = C[j]
    
    xorq  %r9, %r9              # l = 0
.dgemm_l_vec:
    cmpq  %r15, %r9
    jge   .dgemm_l_vec_done
    movq  %r15, %rax
    subq  %r9, %rax
    cmpq  $4, %rax
    jl    .dgemm_l_scalar
    
    vmovupd (%rcx,%r9,8), %ymm3
    vmovupd (%rdi,%r9,8), %ymm4
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%r9,8)
    addq  $4, %r9
    jmp   .dgemm_l_vec
.dgemm_l_vec_done:
    jmp   .dgemm_l_scalar_done

.dgemm_l_scalar:
    cmpq  %r15, %r9
    jge   .dgemm_l_scalar_done
    vmovsd (%rcx,%r9,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vmovsd (%rdi,%r9,8), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rdi,%r9,8)
    incq  %r9
    jmp   .dgemm_l_scalar
.dgemm_l_scalar_done:
    incq  %rbp
    jmp   .dgemm_j_loop

.dgemm_i_end:
    incq  %rbx
    jmp   .dgemm_i_loop

.done:
    addq  $64, %rsp            # clean up local space
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret
