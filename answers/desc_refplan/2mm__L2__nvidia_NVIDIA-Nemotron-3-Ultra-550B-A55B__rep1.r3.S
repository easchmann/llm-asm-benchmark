.section .text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Load stack arguments: B, C, D (after 48 bytes of saved registers)
    mov 56(%rsp), %r10      # B base
    mov 64(%rsp), %r11      # C base
    mov 72(%rsp), %r12      # D base (will be reloaded in phase 2)

    # Save tmp base (passed in r8) into callee-saved r12
    mov %r8, %r12           # r12 = tmp base (constant)

    # Broadcast beta to ymm3 for vector scaling
    vbroadcastsd %xmm1, %ymm3

    # ------------------------------------------------------------
    # Phase 1: tmp = alpha * A * B
    # tmp (ni x nj), A (ni x nk), B (nk x nj)
    # ------------------------------------------------------------
    mov %r9, %r14           # r14 = A row pointer (starts at A base)
    mov %r12, %r13          # r13 = tmp row pointer (starts at tmp base)
    mov %rsi, %r9
    andq $-4, %r9           # r9 = nj & -4 (vector limit for nj)

    xor %rbx, %rbx          # i = 0
.L_phase1_i_loop:
    cmp %rdi, %rbx
    jge .L_phase1_done

    # Zero tmp row (r13 points to current row)
    # Vector part
    test %r9, %r9
    jz .L_p1_zero_scalar
    xor %rax, %rax
    vxorpd %ymm4, %ymm4, %ymm4
.L_p1_zero_vec:
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    cmp %r9, %rax
    jl .L_p1_zero_vec

.L_p1_zero_scalar:
    # Scalar tail for zeroing
    mov %rsi, %rax          # nj
    sub %r9, %rax           # remaining elements
    jz .L_p1_zero_done
    lea (%r13,%r9,8), %r8   # r8 = tmp row + vec_limit*8 (r8 free as temp)
    vxorpd %xmm4, %xmm4, %xmm4
.L_p1_zero_scalar_loop:
    vmovsd %xmm4, (%r8)
    addq $8, %r8
    dec %rax
    jnz .L_p1_zero_scalar_loop
.L_p1_zero_done:

    # Inner loop over k
    xor %rbp, %rbp          # k = 0
    mov %r10, %r15          # r15 = B row pointer (starts at B base)
.L_phase1_k_loop:
    cmp %rdx, %rbp
    jge .L_phase1_k_done

    # Load A[i][k], multiply by alpha, broadcast to ymm2
    vmovsd (%r14,%rbp,8), %xmm2
    mulsd %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Vector part over j
    test %r9, %r9
    jz .L_p1_k_scalar
    xor %rax, %rax
.L_p1_k_vec:
    vmovupd (%r15,%rax,8), %ymm4          # load B[k][j..j+3]
    vmulpd %ymm2, %ymm4, %ymm4            # multiply by alpha*A[i][k]
    vmovupd (%r13,%rax,8), %ymm5          # load tmp[i][j..j+3]
    vaddpd %ymm4, %ymm5, %ymm5            # accumulate
    vmovupd %ymm5, (%r13,%rax,8)          # store
    addq $4, %rax
    cmp %r9, %rax
    jl .L_p1_k_vec

.L_p1_k_scalar:
    # Scalar tail over j
    mov %rsi, %rax          # nj
    sub %r9, %rax           # remaining
    jz .L_p1_k_scalar_done
    lea (%r15,%r9,8), %r8   # r8 = B[k] + vec_limit*8
    lea (%r13,%r9,8), %r11  # r11 = tmp[i] + vec_limit*8 (r11 free in phase 1)
.L_p1_k_scalar_loop:
    vmovsd (%r8), %xmm4
    mulsd %xmm2, %xmm4
    vmovsd (%r11), %xmm5
    addsd %xmm4, %xmm5
    vmovsd %xmm5, (%r11)
    addq $8, %r8
    addq $8, %r11
    dec %rax
    jnz .L_p1_k_scalar_loop
.L_p1_k_scalar_done:

    # Advance to next row of B
    lea (%r15,%rsi,8), %r15   # r15 += nj*8
    incq %rbp
    jmp .L_phase1_k_loop
.L_phase1_k_done:

    # Advance tmp and A row pointers for next i
    lea (%r13,%rsi,8), %r13   # tmp row += nj*8
    lea (%r14,%rdx,8), %r14   # A row += nk*8
    incq %rbx
    jmp .L_phase1_i_loop
.L_phase1_done:

    # ------------------------------------------------------------
    # Phase 2: D = beta * D + tmp * C
    # D (ni x nl), tmp (ni x nj), C (nj x nl)
    # ------------------------------------------------------------
    mov 72(%rsp), %r14      # reload D base into r14 (D row pointer)
    mov %r12, %r13          # r13 = tmp row pointer (reset to tmp base)
    mov %rcx, %r9
    andq $-4, %r9           # r9 = nl & -4 (vector limit for nl)

    xor %rbx, %rbx          # i = 0
.L_phase2_i_loop:
    cmp %rdi, %rbx
    jge .L_phase2_done

    # Scale D row by beta
    # Vector part
    test %r9, %r9
    jz .L_p2_scale_scalar
    xor %rax, %rax
.L_p2_scale_vec:
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    cmp %r9, %rax
    jl .L_p2_scale_vec

.L_p2_scale_scalar:
    # Scalar tail for scaling
    mov %rcx, %rax          # nl
    sub %r9, %rax           # remaining
    jz .L_p2_scale_done
    lea (%r14,%r9,8), %r10  # r10 = D row + vec_limit*8 (r10 free)
.L_p2_scale_scalar_loop:
    vmovsd (%r10), %xmm4
    mulsd %xmm1, %xmm4
    vmovsd %xmm4, (%r10)
    addq $8, %r10
    dec %rax
    jnz .L_p2_scale_scalar_loop
.L_p2_scale_done:

    # Inner loop over j
    xor %rbp, %rbp          # j = 0
    mov %r11, %r15          # r15 = C row pointer (starts at C base)
.L_phase2_j_loop:
    cmp %rsi, %rbp
    jge .L_phase2_j_done

    # Broadcast tmp[i][j] to ymm2
    vmovsd (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Vector part over l
    test %r9, %r9
    jz .L_p2_j_scalar
    xor %rax, %rax
.L_p2_j_vec:
    vmovupd (%r15,%rax,8), %ymm4          # load C[j][l..l+3]
    vmulpd %ymm2, %ymm4, %ymm4            # multiply by tmp[i][j]
    vmovupd (%r14,%rax,8), %ymm5          # load D[i][l..l+3]
    vaddpd %ymm4, %ymm5, %ymm5            # accumulate
    vmovupd %ymm5, (%r14,%rax,8)          # store
    addq $4, %rax
    cmp %r9, %rax
    jl .L_p2_j_vec

.L_p2_j_scalar:
    # Scalar tail over l
    mov %rcx, %rax          # nl
    sub %r9, %rax           # remaining
    jz .L_p2_j_scalar_done
    lea (%r15,%r9,8), %r8   # r8 = C[j] + vec_limit*8 (r8 free)
    lea (%r14,%r9,8), %r10  # r10 = D[i] + vec_limit*8 (r10 free)
.L_p2_j_scalar_loop:
    vmovsd (%r8), %xmm4
    mulsd %xmm2, %xmm4
    vmovsd (%r10), %xmm5
    addsd %xmm4, %xmm5
    vmovsd %xmm5, (%r10)
    addq $8, %r8
    addq $8, %r10
    dec %rax
    jnz .L_p2_j_scalar_loop
.L_p2_j_scalar_done:

    # Advance to next row of C
    lea (%r15,%rcx,8), %r15   # r15 += nl*8
    incq %rbp
    jmp .L_phase2_j_loop
.L_phase2_j_done:

    # Advance D and tmp row pointers for next i
    lea (%r14,%rcx,8), %r14   # D row += nl*8
    lea (%r13,%rsi,8), %r13   # tmp row += nj*8
    incq %rbx
    jmp .L_phase2_i_loop
.L_phase2_done:

    # Epilogue
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size mm2, .-mm2
