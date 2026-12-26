.section .text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load integer arguments into callee-saved registers
    movq %rdi, %r12       # ni
    movq %rsi, %r13       # nj
    movq %rdx, %r14       # nk
    movq %rcx, %r15       # nl

    # Save tmp and A bases (callee-saved)
    movq %r8, %rbx        # tmp
    movq %r9, %rbp        # A

    # Load B, C, D from stack (7th, 8th, 9th arguments)
    movq 56(%rsp), %r10   # B
    movq 64(%rsp), %r11   # C
    movq 72(%rsp), %r8    # D

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm0   # alpha
    vbroadcastsd %xmm1, %ymm1   # beta

    # Precompute nj*8 and nk*8
    movq %r13, %rsi
    shlq $3, %rsi                 # rsi = nj8
    movq %r14, %rdi
    shlq $3, %rdi                 # rdi = nk8

    # ---------------------------------------------------------
    # Phase 1: tmp = alpha * A * B
    # ---------------------------------------------------------
    # Save C and D bases on stack (free r11, r8)
    pushq %r11
    pushq %r8

    # Initialize row pointers and outer loop counter
    movq %rbp, %r9        # A_row = A
    movq %rbx, %r8        # tmp_row = tmp
    xorq %r11, %r11       # i = 0 (in r11)

.L_outer_i_p1:
    cmpq %r12, %r11
    jge .L_phase1_done

    xorq %rcx, %rcx       # j = 0

.L_vec_j_p1:
    # Check if j+3 < nj (vector loop condition)
    leaq 3(%rcx), %rdx
    cmpq %r13, %rdx
    jge .L_scalar_j_p1

    # Vectorized inner product for 4 columns
    vxorpd %ymm2, %ymm2, %ymm2          # accumulator = 0
    leaq (%r10,%rcx,8), %rax            # B_ptr = B + j*8
    xorq %rdx, %rdx                     # k = 0

.L_inner_k_p1:
    vbroadcastsd (%r9,%rdx,8), %ymm3    # broadcast A[i*nk + k]
    vmovupd (%rax), %ymm4               # load B[k*nj + j : j+3]
    vmulpd %ymm4, %ymm3, %ymm4          # multiply
    vaddpd %ymm4, %ymm2, %ymm2          # accumulate
    addq %rsi, %rax                     # B_ptr += nj8
    incq %rdx
    cmpq %r14, %rdx
    jl .L_inner_k_p1

    vmulpd %ymm0, %ymm2, %ymm2          # multiply by alpha
    vmovupd %ymm2, (%r8,%rcx,8)         # store to tmp
    addq $4, %rcx                       # j += 4
    jmp .L_vec_j_p1

.L_scalar_j_p1:
    cmpq %r13, %rcx
    jge .L_outer_i_p1_next

    # Scalar inner product for remaining 1-3 columns
    vxorpd %xmm2, %xmm2, %xmm2
    leaq (%r10,%rcx,8), %rax            # B_ptr
    xorq %rdx, %rdx

.L_inner_k_scalar_p1:
    vmovsd (%r9,%rdx,8), %xmm3
    vmovsd (%rax), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    addq %rsi, %rax
    incq %rdx
    cmpq %r14, %rdx
    jl .L_inner_k_scalar_p1

    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r8,%rcx,8)
    incq %rcx
    jmp .L_scalar_j_p1

.L_outer_i_p1_next:
    incq %r11
    addq %rdi, %r9          # A_row += nk8
    addq %rsi, %r8          # tmp_row += nj8
    jmp .L_outer_i_p1

.L_phase1_done:
    # Restore C and D bases
    popq %r8                # D_base
    popq %r11               # C_base

    # ---------------------------------------------------------
    # Phase 2: D = beta * D + tmp * C
    # ---------------------------------------------------------
    # Precompute nl*8
    movq %r15, %rdi
    shlq $3, %rdi                 # rdi = nl8

    # Initialize outer loop counter and row pointers
    movq %r8, %r10                # D_row = D_base
    xorq %r8, %r8                 # i = 0 (in r8)
    movq %rbx, %r9                # tmp_row = tmp_base

.L_outer_i_p2:
    cmpq %r12, %r8
    jge .L_phase2_done

    xorq %rcx, %rcx               # j = 0

.L_vec_j_p2:
    leaq 3(%rcx), %rdx
    cmpq %r15, %rdx
    jge .L_scalar_j_p2

    # Load D[j:j+3] and scale by beta
    vmovupd (%r10,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2

    # Inner loop over k
    leaq (%r11,%rcx,8), %rax      # C_ptr = C + j*8
    xorq %rdx, %rdx               # k = 0

.L_inner_k_p2:
    vbroadcastsd (%r9,%rdx,8), %ymm3   # broadcast tmp[i*nj + k]
    vmovupd (%rax), %ymm4              # load C[k*nl + j : j+3]
    vmulpd %ymm4, %ymm3, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    addq %rdi, %rax                    # C_ptr += nl8
    incq %rdx
    cmpq %r13, %rdx
    jl .L_inner_k_p2

    vmovupd %ymm2, (%r10,%rcx,8)       # store to D
    addq $4, %rcx
    jmp .L_vec_j_p2

.L_scalar_j_p2:
    cmpq %r15, %rcx
    jge .L_outer_i_p2_next

    # Scalar version for remainder columns
    vmovsd (%r10,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2

    leaq (%r11,%rcx,8), %rax      # C_ptr
    xorq %rdx, %rdx

.L_inner_k_scalar_p2:
    vmovsd (%r9,%rdx,8), %xmm3
    vmovsd (%rax), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    addq %rdi, %rax
    incq %rdx
    cmpq %r13, %rdx
    jl .L_inner_k_scalar_p2

    vmovsd %xmm2, (%r10,%rcx,8)
    incq %rcx
    jmp .L_scalar_j_p2

.L_outer_i_p2_next:
    incq %r8
    addq %rsi, %r9          # tmp_row += nj8
    addq %rdi, %r10         # D_row += nl8
    jmp .L_outer_i_p2

.L_phase2_done:
    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size mm2, .-mm2
