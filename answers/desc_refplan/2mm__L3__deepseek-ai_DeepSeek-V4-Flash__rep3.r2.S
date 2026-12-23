.section .text
.globl mm2
.type mm2, @function

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack after 6 pushes: 48 bytes
    # B, C, D at 56(%rsp), 64(%rsp), 72(%rsp)
    
    # Save original sizes in callee-saved registers
    movq %rdi, %r15          # r15 = ni
    movq %rsi, %r14          # r14 = nj
    movq %rdx, %r13          # r13 = nk
    movq %rcx, %r12          # r12 = nl

    # Load B, C, D pointers
    movq 56(%rsp), %r10      # r10 = B
    movq 64(%rsp), %r11      # r11 = C
    movq 72(%rsp), %r12      # r12 = D  (but r12 holds nl, save D elsewhere)
    
    # Save D pointer in a stack slot (below pushed regs, negative offset is okay)
    # Use a free callee-saved? We have rbx, rbp free. Use rbp for D pointer.
    movq 72(%rsp), %rbp

    # Phase 1: tmp = alpha * A * B
    # r8 = tmp, r9 = A, r10 = B, r11 = C, rbp = D
    xorq %rbx, %rbx          # i = 0

.P1_i_loop:
    cmpq %r15, %rbx
    jge .P1_done

    # tmp row: rax = tmp + i*nj*8
    movq %r8, %rax
    movq %r14, %rcx
    imulq %rbx, %rcx
    leaq (%rax,%rcx,8), %rax

    # A row: rcx = A + i*nk*8
    movq %r9, %rcx
    movq %r13, %rdx
    imulq %rbx, %rdx
    leaq (%rcx,%rdx,8), %rcx

    # Zero tmp row (vector + scalar)
    xorq %rdx, %rdx          # j = 0
.P1_zero_vec:
    cmpq %r14, %rdx
    jge .P1_zero_done
    vxorps %ymm2, %ymm2, %ymm2
    vmovups %ymm2, (%rax,%rdx,8)
    addq $4, %rdx
    jmp .P1_zero_vec
.P1_zero_done:
    # scalar tail for zeroing
    # (none needed because we already covered multiples of 4, and tail is handled by
    #  the scalar loop below; but we must zero the tail too)
    # Actually we need a separate scalar zero loop
    # Correct approach: first vector, then scalar
    # But we jumped to .P1_zero_done after vector; need scalar tail
    # Fix: do vector, then scalar tail
    # We'll restructure: compute vector count, then scalar
    # Let's do it properly:
    
    # Zero tmp row - do it with a simple scalar loop if nj not multiple of 4
    # Simpler: use scalar loop for zeroing entire row
    xorq %rdx, %rdx
.P1_zero_scalar:
    cmpq %r14, %rdx
    jge .P1_zero_loop_done
    vxorps %xmm2, %xmm2, %xmm2
    vmovsd %xmm2, (%rax,%rdx,8)
    incq %rdx
    jmp .P1_zero_scalar
.P1_zero_loop_done:

    # k loop
    xorq %rbp2, %rbp2        # k = 0 (use rbp but we need original rbp? rbp holds D; use r12? 
    # We have rbp as D pointer, so use r12 as loop counter? But r12 is nl.
    # Use rbx for i, rbp for k (but rbp is D). Let's use a different register.
    # We have rbx, rbp, r12, r13, r14, r15 in use: rbx=i, rbp=D, r12=nl, r13=nk, r14=nj, r15=ni.
    # Free: rdi, rsi, rdx, rcx, rax, r8, r9, r10, r11. Use rsi for k.
    xorq %rsi, %rsi          # k = 0
.P1_k_loop:
    cmpq %r13, %rsi
    jge .P1_next_i

    # s = alpha * A[i][k]
    movsd (%rcx,%rsi,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # B row: rdx = B + k*nj*8
    movq %r10, %rdx          # B base (r10 holds B)
    movq %r14, %rdi
    imulq %rsi, %rdi
    leaq (%rdx,%rdi,8), %rdx # rdx = B row k

    # j loop over tmp row
    xorq %rdi, %rdi          # j = 0
.P1_j_loop:
    cmpq %r14, %rdi
    jge .P1_j_done

    # vector part (4 elements) - only if j+3 < nj
    movq %r14, %r11
    subq %rdi, %r11          # remaining elements
    cmpq $3, %r11
    jl .P1_j_scalar

    vmovupd (%rdx,%rdi,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%rax,%rdi,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vmovupd %ymm4, (%rax,%rdi,8)
    addq $4, %rdi
    jmp .P1_j_loop

.P1_j_scalar:
    cmpq %r14, %rdi
    jge .P1_j_done
    movsd (%rdx,%rdi,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd (%rax,%rdi,8), %xmm4, %xmm4
    vmovsd %xmm4, (%rax,%rdi,8)
    incq %rdi
    jmp .P1_j_scalar

.P1_j_done:
    incq %rsi
    jmp .P1_k_loop

.P1_next_i:
    incq %rbx
    jmp .P1_i_loop

.P1_done:

    # Phase 2: D = beta * D + tmp * C
    # rbx = i, rbp = D pointer, r12 = nl, r13 = nk, r14 = nj, r15 = ni
    # r8 = tmp, r9 = A, r10 = B, r11 = C, r12 = nl, rbp = D
    xorq %rbx, %rbx          # i = 0

.P2_i_loop:
    cmpq %r15, %rbx
    jge .P2_done

    # tmp row: rax = tmp + i*nj*8
    movq %r8, %rax
    movq %r14, %rcx
    imulq %rbx, %rcx
    leaq (%rax,%rcx,8), %rax

    # D row: rcx = D + i*nl*8
    movq %rbp, %rcx
    movq %r12, %rdx
    imulq %rbx, %rdx
    leaq (%rcx,%rdx,8), %rcx

    # Scale D row by beta (vector + scalar)
    vbroadcastsd %xmm1, %ymm3
    xorq %rdx, %rdx          # l = 0
.P2_scale_vec:
    movq %r12, %rsi
    subq %rdx, %rsi
    cmpq $3, %rsi
    jl .P2_scale_scalar
    vmovupd (%rcx,%rdx,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rdx,8)
    addq $4, %rdx
    jmp .P2_scale_vec

.P2_scale_scalar:
    cmpq %r12, %rdx
    jge .P2_scale_done
    vmovsd (%rcx,%rdx,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx,%rdx,8)
    incq %rdx
    jmp .P2_scale_scalar

.P2_scale_done:

    # j loop over tmp row
    xorq %rsi, %rsi          # j = 0
.P2_j_loop:
    cmpq %r14, %rsi
    jge .P2_next_i

    # s = tmp[i][j]
    movsd (%rax,%rsi,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C row: rdx = C + j*nl*8
    movq %r11, %rdx          # C base
    movq %r12, %rdi
    imulq %rsi, %rdi
    leaq (%rdx,%rdi,8), %rdx # rdx = C row j

    # l loop
    xorq %rdi, %rdi          # l = 0
.P2_l_loop:
    cmpq %r12, %rdi
    jge .P2_l_done

    # vector part
    movq %r12, %r8
    subq %rdi, %r8
    cmpq $3, %r8
    jl .P2_l_scalar

    vmovupd (%rdx,%rdi,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%rcx,%rdi,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vmovupd %ymm4, (%rcx,%rdi,8)
    addq $4, %rdi
    jmp .P2_l_loop

.P2_l_scalar:
    cmpq %r12, %rdi
    jge .P2_l_done
    movsd (%rdx,%rdi,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd (%rcx,%rdi,8), %xmm4, %xmm4
    vmovsd %xmm4, (%rcx,%rdi,8)
    incq %rdi
    jmp .P2_l_scalar

.P2_l_done:
    incq %rsi
    jmp .P2_j_loop

.P2_next_i:
    incq %rbx
    jmp .P2_i_loop

.P2_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size mm2, .-mm2
