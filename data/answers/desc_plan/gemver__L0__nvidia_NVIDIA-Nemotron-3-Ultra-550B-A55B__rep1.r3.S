.section .text
.globl gemver
.type gemver, @function
gemver:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers (RBX, RBP, R12-R15)
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Argument shuffling (System V AMD64 ABI)
    # On entry:
    #   RDI = n, XMM0 = alpha, XMM1 = beta
    #   RSI = A, RDX = u1, RCX = v1, R8 = u2, R9 = v2
    #   Stack (relative to original RSP): 8=w, 16=x, 24=y, 32=z
    # After 6 pushes (48 bytes), stack args are at 56,64,72,80(%rsp)
    # ------------------------------------------------------------
    movq    %r8,  %rbx          # u2  -> RBX (callee-saved)
    movq    %r9,  %rbp          # v2  -> RBP (callee-saved)
    movq    56(%rsp), %r8       # w   -> R8  (caller-saved)
    movq    64(%rsp), %r9       # x   -> R9
    movq    72(%rsp), %r10      # y   -> R10
    movq    80(%rsp), %r11      # z   -> R11

    movq    %rdi, %r15          # n   -> R15
    movq    %rsi, %r14          # A   -> R14
    movq    %rdx, %r13          # u1  -> R13
    movq    %rcx, %r12          # v1  -> R12

    # Row stride in bytes = n * 8
    movq    %r15, %rdx
    shlq    $3, %rdx            # RDX = n*8

    # Broadcast alpha / beta once (AVX2)
    vbroadcastsd %xmm0, %ymm0   # YMM0 = alpha (broadcast)
    vmovapd      %xmm0, %xmm8   # XMM8 = alpha (scalar for kernel 4)
    vbroadcastsd %xmm1, %ymm1   # YMM1 = beta  (broadcast)

    # ============================================================
    # Kernel 1: A += u1*v1^T + u2*v2^T   (rank-2 update)
    # ============================================================
    movq    %r14, %rdi          # RDI = current row base (starts at A)
    xorq    %rcx, %rcx          # RCX = i = 0

.L_k1_outer:
    # Broadcast u1[i] and u2[i]
    movsd   (%r13,%rcx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2   # YMM2 = u1[i]
    movsd   (%rbx,%rcx,8), %xmm3
    vbroadcastsd %xmm3, %ymm3   # YMM3 = u2[i]

    # Compute vector loop limit (n rounded down to multiple of 4)
    movq    %r15, %rax
    andq    $-4, %rax           # RAX = vec_limit = n & ~3
    xorq    %rsi, %rsi          # RSI = j = 0

.L_k1_inner_vec:
    cmpq    %rax, %rsi
    jge     .L_k1_inner_scalar  # exit vector loop when j >= vec_limit

    vmovupd (%r12,%rsi,8), %ymm4    # v1[j..j+3]
    vmovupd (%rbp,%rsi,8), %ymm5    # v2[j..j+3]

    vmulpd  %ymm2, %ymm4, %ymm4     # u1[i]*v1
    vmulpd  %ymm3, %ymm5, %ymm5     # u2[i]*v2
    vaddpd  %ymm5, %ymm4, %ymm4     # combined update

    vmovupd (%rdi,%rsi,8), %ymm6    # A[i,j..j+3]
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%rdi,%rsi,8)    # store back

    addq    $4, %rsi
    jmp     .L_k1_inner_vec

.L_k1_inner_scalar:
    cmpq    %r15, %rsi
    jge     .L_k1_next_row

    movsd   (%r12,%rsi,8), %xmm4    # v1[j]
    mulsd   %xmm2, %xmm4            # u1[i]*v1[j]
    movsd   (%rbp,%rsi,8), %xmm5    # v2[j]
    mulsd   %xmm3, %xmm5            # u2[i]*v2[j]
    addsd   %xmm5, %xmm4

    movsd   (%rdi,%rsi,8), %xmm6    # A[i,j]
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%rdi,%rsi,8)

    incq    %rsi
    jmp     .L_k1_inner_scalar

.L_k1_next_row:
    addq    %rdx, %rdi              # advance to next row
    incq    %rcx
    cmpq    %r15, %rcx
    jl      .L_k1_outer

    # ============================================================
    # Kernel 2: x += beta * A^T * y
    # ============================================================
    movq    %r14, %rdi              # RDI = row base (A + j*stride)
    xorq    %rcx, %rcx              # RCX = j = 0

.L_k2_outer:
    # beta * y[j] -> broadcast to YMM9
    movsd   (%r10,%rcx,8), %xmm9    # y[j]
    mulsd   %xmm1, %xmm9            # beta * y[j]  (XMM1 = beta)
    vbroadcastsd %xmm9, %ymm9       # YMM9 = beta*y[j]

    # Vector loop limit for inner loop (i)
    movq    %r15, %rax
    andq    $-4, %rax               # RAX = vec_limit = n & ~3
    xorq    %rsi, %rsi              # RSI = i = 0

.L_k2_inner_vec:
    cmpq    %rax, %rsi
    jge     .L_k2_inner_scalar

    vmovupd (%rdi,%rsi,8), %ymm4    # A[j,i..i+3]
    vmulpd  %ymm9, %ymm4, %ymm4     # beta*y[j] * A
    vmovupd (%r9,%rsi,8), %ymm6     # x[i..i+3]
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%r9,%rsi,8)     # store x

    addq    $4, %rsi
    jmp     .L_k2_inner_vec

.L_k2_inner_scalar:
    cmpq    %r15, %rsi
    jge     .L_k2_next_row

    movsd   (%rdi,%rsi,8), %xmm4    # A[j,i]
    mulsd   %xmm9, %xmm4            # beta*y[j]*A[j,i]
    movsd   (%r9,%rsi,8), %xmm5     # load x[i]
    addsd   %xmm4, %xmm5            # x[i] += ...
    movsd   %xmm5, (%r9,%rsi,8)     # store x[i]

    incq    %rsi
    jmp     .L_k2_inner_scalar

.L_k2_next_row:
    addq    %rdx, %rdi              # next row of A
    incq    %rcx
    cmpq    %r15, %rcx
    jl      .L_k2_outer

    # ============================================================
    # Kernel 3: x += z
    # ============================================================
    movq    %r15, %rax
    andq    $-4, %rax               # RAX = vec_limit = n & ~3
    xorq    %rcx, %rcx              # RCX = i = 0

.L_k3_vec:
    cmpq    %rax, %rcx
    jge     .L_k3_scalar

    vmovupd (%r9,%rcx,8), %ymm4     # x
    vmovupd (%r11,%rcx,8), %ymm5    # z
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r9,%rcx,8)     # x += z
    addq    $4, %rcx
    jmp     .L_k3_vec

.L_k3_scalar:
    cmpq    %r15, %rcx
    jge     .L_k3_done
    movsd   (%r9,%rcx,8), %xmm4
    addsd   (%r11,%rcx,8), %xmm4
    movsd   %xmm4, (%r9,%rcx,8)
    incq    %rcx
    jmp     .L_k3_scalar

.L_k3_done:

    # ============================================================
    # Kernel 4: w += alpha * A * x
    # ============================================================
    movq    %r14, %rdi              # RDI = row base (A)
    xorq    %rcx, %rcx              # RCX = i = 0

.L_k4_outer:
    vxorpd  %xmm0, %xmm0, %xmm0     # XMM0 = dot product accumulator (scalar)
    
    # Vector loop limit for inner loop (j)
    movq    %r15, %rax
    andq    $-4, %rax               # RAX = vec_limit = n & ~3
    xorq    %rsi, %rsi              # RSI = j = 0

.L_k4_inner_vec:
    cmpq    %rax, %rsi
    jge     .L_k4_inner_scalar

    vmovupd (%rdi,%rsi,8), %ymm4    # A[i,j..j+3]
    vmovupd (%r9,%rsi,8), %ymm5     # x[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm4     # A*x

    # Horizontal sum of YMM4 -> XMM4
    vextractf128 $1, %ymm4, %xmm1   # high 128 bits
    vaddpd  %xmm1, %xmm4, %xmm4     # add high to low
    vhaddpd %xmm4, %xmm4, %xmm4     # horizontal add -> XMM4[0] = sum of 4
    vaddsd  %xmm4, %xmm0, %xmm0     # accumulate

    addq    $4, %rsi
    jmp     .L_k4_inner_vec

.L_k4_inner_scalar:
    cmpq    %r15, %rsi
    jge     .L_k4_outer_next

    movsd   (%rdi,%rsi,8), %xmm4    # A[i,j]
    mulsd   (%r9,%rsi,8), %xmm4     # A[i,j]*x[j]
    addsd   %xmm4, %xmm0            # accumulate
    incq    %rsi
    jmp     .L_k4_inner_scalar

.L_k4_outer_next:
    # Multiply by alpha
    vmulsd  %xmm8, %xmm0, %xmm0     # alpha * dot
    # w[i] += alpha * dot
    movsd   (%r8,%rcx,8), %xmm1     # w[i]
    vaddsd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%r8,%rcx,8)     # store w[i]

    addq    %rdx, %rdi              # next row
    incq    %rcx
    cmpq    %r15, %rcx
    jl      .L_k4_outer

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemver, .-gemver
