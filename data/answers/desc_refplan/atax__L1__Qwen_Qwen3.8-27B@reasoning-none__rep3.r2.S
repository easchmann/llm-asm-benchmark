    .text
    .globl atax
    .type atax, @function
atax:
    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    # Caller-saved registers only.

    # Compute n_vec = n & ~3
    movq    $0, r11
    andq    rsi, r11

    # --- Clear y[0..n-1] ---
    xorl    r10d, r10d          # r10 = 0 (element index)
    # Vector clear
    cmpl    r10d, r11d
    jge     1f
    vpxor   ymm0, ymm0, ymm0
.Lclear_vec:
    vmovupd ymm0, (r8, r10, 8)
    addl    $4, r10d
    cmpl    r10d, r11d
    jl      .Lclear_vec
1:
    # Scalar clear
    cmpl    r10d, rsi
    jge     .Lrow_start
.Lclear_scl:
    vxorpd  xmm0, xmm0, xmm0
    vmovsd  (r8, r10, 8), xmm0
    incl    r10d
    cmpl    r10d, rsi
    jl      .Lclear_scl

.Lrow_start:
    testq   rdi, rdi
    jle     .Ldone

.Lrow_loop:
    # --- Dot product: s = sum_j A[i][j]*x[j] ---
    vpxor   ymm0, ymm0, ymm0
    xorl    r10d, r10d
    # Vector part
    cmpl    r10d, r11d
    jge     .Ldot_scl_start
.Ldot_vec:
    vmovupd ymm1, (rdx, r10, 8)
    vmovupd ymm2, (rcx, r10, 8)
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    addl    $4, r10d
    cmpl    r10d, r11d
    jl      .Ldot_vec

    # Sum lanes of ymm0
    vextractf128 xmm1, ymm0, 1
    vextractf128 xmm2, ymm0, 0
    vaddpd   xmm1, xmm1, xmm2
    vshufpd  xmm2, xmm1, xmm1, $1
    vaddpd   xmm1, xmm1, xmm2
    # Now xmm1 has the sum of all 4 lanes in its low element
    # Move to xmm3 for use in scalar part
    vmovsd  xmm3, xmm1

.Ldot_scl_start:
    # Scalar part
    cmpl    r10d, rsi
    jge     .Lstore_tmp
.Ldot_scl:
    vmovsd  xmm1, (rdx, r10, 8)
    vmulsd  xmm1, xmm1, (rcx, r10, 8)
    vaddsd  xmm3, xmm3, xmm1
    incl    r10d
    cmpl    r10d, rsi
    jl      .Ldot_scl

.Lstore_tmp:
    vmovsd  (r9), xmm3

    # --- Update y[j] += A[i][j] * s ---
    # Broadcast s to all 4 lanes of ymm0
    vbroadcastsd ymm0, (r9)

    # Vector update: j = 0..n_vec-1 step 4
    xorl    r10d, r10d
    cmpl    r10d, r11d
    jge     .Lupdate_scl_start
.Lupdate_vec:
    vmovupd ymm1, (rdx, r10, 8)      # A[i][j..j+3]
    vmulpd  ymm1, ymm1, ymm0         # * s
    vaddpd  ymm1, ymm1, (r8, r10, 8) # + y[j..j+3]
    vmovupd (r8, r10, 8), ymm1       # store back
    addl    $4, r10d
    cmpl    r10d, r11d
    jl      .Lupdate_vec

.Lupdate_scl_start:
    # Scalar update
    cmpl    r10d, rsi
    jge     .Ladvance_row
.Lupdate_scl:
    vmovsd  xmm1, (rdx, r10, 8)
    vmulsd  xmm1, xmm1, xmm3         # xmm3 holds s
    vaddsd  (r8, r10, 8), (r8, r10, 8), xmm1
    incl    r10d
    cmpl    r10d, rsi
    jl      .Lupdate_scl

.Ladvance_row:
    # Advance pointers
    movq    rsi, rax
    salq    rax, $3                   # 8*n bytes
    addq    rax, rdx
    addq    $8, r9
    decq    rdi
    jnz     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size atax, .-atax
