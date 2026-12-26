.section .text
.globl mm2
.type mm2, @function
.p2align 4
mm2:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load integer arguments into callee-saved registers
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl

    # Broadcast alpha and beta to YMM registers for later use
    vbroadcastsd %xmm0, %ymm10  # alpha_vec
    vbroadcastsd %xmm1, %ymm11  # beta_vec

    # Load pointer arguments (first two pointers in registers, rest on stack)
    movq    %r8, %r10           # tmp
    movq    %r9, %r11           # A
    # Stack arguments: after 6 pushes (48 bytes), original stack args at:
    # 8(%rsp) -> B, 16(%rsp) -> C, 24(%rsp) -> D become 56, 64, 72(%rsp)
    movq    56(%rsp), %r8       # B
    movq    64(%rsp), %r9       # C
    movq    72(%rsp), %rdx      # D
    movq    %rdx, %rbp          # save D base in %rbp (callee-saved)

    # ------------------------------------------------------------
    # Phase 1: tmp = A * B  (tmp is ni x nj, A is ni x nk, B is nk x nj)
    # Zero tmp (size ni * nj)
    movq    %r12, %rax
    imulq   %r13, %rax          # rax = ni * nj
    vxorpd  %ymm0, %ymm0, %ymm0 # zero vector
    movq    %r10, %rdi          # tmp base
    movq    %rax, %rcx
    shrq    $2, %rcx            # number of YMM stores (4 doubles each)
    jz      zero_remainder
zero_vec_loop:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rcx
    jnz     zero_vec_loop
zero_remainder:
    andq    $3, %rax            # remainder elements (0-3)
    jz      zero_done
zero_scalar_loop:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rax
    jnz     zero_scalar_loop
zero_done:

    # Compute tmp = A * B using i-k-j loop order (vectorized over j)
    xorq    %rbx, %rbx          # i = 0
loop_i:
    cmpq    %r12, %rbx
    jge     loop_i_done

    # tmp_row = tmp + i * nj
    movq    %r10, %rdi
    movq    %rbx, %rax
    imulq   %r13, %rax
    leaq    (%rdi,%rax,8), %rdi     # %rdi = tmp_row

    # A_row = A + i * nk
    movq    %r11, %rsi
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    (%rsi,%rax,8), %rsi     # %rsi = A_row

    xorq    %rcx, %rcx          # k = 0
loop_k:
    cmpq    %r14, %rcx
    jge     loop_k_done

    # Load a = A_row[k] and broadcast
    vmovsd  (%rsi,%rcx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0       # %ymm0 = a

    # B_row = B + k * nj
    movq    %r8, %rax
    movq    %rcx, %rdx
    imulq   %r13, %rdx
    leaq    (%rax,%rdx,8), %rax     # %rax = B_row

    # Vectorized j loop (step 4)
    xorq    %rdx, %rdx          # j = 0
    movq    %r13, %r9           # use %r9 as temporary for nj/4 (C not needed here)
    shrq    $2, %r9
    jz      vec_j_done
vec_j_loop:
    vmovupd (%rdi,%rdx,8), %ymm1     # tmp_vec
    vmovupd (%rax,%rdx,8), %ymm2     # B_vec
    vmulpd  %ymm0, %ymm2, %ymm3      # %ymm3 = a * B_vec
    vaddpd  %ymm3, %ymm1, %ymm1      # tmp_vec += a * B_vec
    vmovupd %ymm1, (%rdi,%rdx,8)
    addq    $4, %rdx
    decq    %r9
    jnz     vec_j_loop
vec_j_done:
    # Remainder j loop (scalar)
    movq    %r13, %r9
    andq    $3, %r9
    jz      scalar_j_done
scalar_j_loop:
    vmovsd  (%rdi,%rdx,8), %xmm1
    vmovsd  (%rax,%rdx,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rdx,8)
    incq    %rdx
    decq    %r9
    jnz     scalar_j_loop
scalar_j_done:

    incq    %rcx
    jmp     loop_k
loop_k_done:

    incq    %rbx
    jmp     loop_i
loop_i_done:

    # ------------------------------------------------------------
    # Phase 2: D = beta * D + alpha * tmp * C
    # Reload C base (was clobbered in phase 1)
    movq    64(%rsp), %r9       # C base

    # Scale D by beta (D is ni x nl, base in %rbp)
    movq    %r12, %rax
    imulq   %r15, %rax          # rax = ni * nl
    vmovapd %ymm11, %ymm1       # beta_vec
    xorq    %rdi, %rdi          # element index
    movq    %rax, %rcx
    shrq    $2, %rcx
    jz      scale_rem
scale_vec_loop:
    vmovupd (%rbp,%rdi,8), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%rdi,8)
    addq    $4, %rdi
    decq    %rcx
    jnz     scale_vec_loop
scale_rem:
    andq    $3, %rax
    jz      scale_done
scale_scalar_loop:
    vmovsd  (%rbp,%rdi,8), %xmm0
    vmulsd  %xmm11, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%rdi,8)
    incq    %rdi
    decq    %rax
    jnz     scale_scalar_loop
scale_done:

    # Accumulate alpha * tmp * C into D (i-j-l loop order, vectorized over l)
    xorq    %rbx, %rbx          # i = 0
loop_i2:
    cmpq    %r12, %rbx
    jge     loop_i2_done

    # tmp_row = tmp + i * nj
    movq    %r10, %rdi
    movq    %rbx, %rax
    imulq   %r13, %rax
    leaq    (%rdi,%rax,8), %rdi

    # D_row = D + i * nl
    movq    %rbp, %rsi
    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%rsi,%rax,8), %rsi

    xorq    %rcx, %rcx          # j = 0
loop_j:
    cmpq    %r13, %rcx
    jge     loop_j_done

    # t = tmp_row[j]; ymm0 = alpha * t
    vmovsd  (%rdi,%rcx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmulpd  %ymm10, %ymm0, %ymm0     # alpha_vec in %ymm10

    # C_row = C + j * nl
    movq    %r9, %r8
    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (%r8,%rax,8), %r8

    # Vectorized l loop (step 4)
    xorq    %rdx, %rdx          # l = 0
    movq    %r15, %r11          # use %r11 for nl/4
    shrq    $2, %r11
    jz      vec_l_done
vec_l_loop:
    vmovupd (%r8,%rdx,8), %ymm1      # C_vec
    vmovupd (%rsi,%rdx,8), %ymm2     # D_vec
    vmulpd  %ymm0, %ymm1, %ymm3      # %ymm3 = alpha*t * C_vec
    vaddpd  %ymm3, %ymm2, %ymm2      # D_vec += ...
    vmovupd %ymm2, (%rsi,%rdx,8)
    addq    $4, %rdx
    decq    %r11
    jnz     vec_l_loop
vec_l_done:
    # Remainder l loop (scalar)
    movq    %r15, %r11
    andq    $3, %r11
    jz      scalar_l_done
scalar_l_loop:
    vmovsd  (%r8,%rdx,8), %xmm1
    vmovsd  (%rsi,%rdx,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rdx,8)
    incq    %rdx
    decq    %r11
    jnz     scalar_l_loop
scalar_l_done:

    incq    %rcx
    jmp     loop_j
loop_j_done:

    incq    %rbx
    jmp     loop_i2
loop_i2_done:

    # Epilogue: restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
