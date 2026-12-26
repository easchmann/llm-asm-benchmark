    .text
    .globl atax
    .type atax, @function
atax:
    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    # Caller-saved: rdi, rsi, rdx, rcx, r8-r11, rax, r10, ymm0-ymm15

    # Compute n_vec = n & ~3
    movq    r11, rsi
    andq    r11, -4

    # --- Clear y[0..n-1] ---
    xorl    r10d, r10d          # r10 = 0 (element index)
    # Vector clear
    cmpl    r10d, r11d
    jge     1f
    vpxor   ymm0, ymm0
.Lclear_vec:
    vmovupd [r8 + r10*8], ymm0
    addl    r10d, 4
    cmpl    r10d, r11d
    jl      .Lclear_vec
1:
    # Scalar clear
    cmpl    r10d, rsi
    jge     .Lrow_start
.Lclear_scl:
    vpxor   xmm0, xmm0
    vmovsd  [r8 + r10*8], xmm0
    incl    r10d
    cmpl    r10d, rsi
    jl      .Lclear_scl

.Lrow_start:
    testq   rdi, rdi
    jle     .Ldone

.Lrow_loop:
    # --- Dot product: s = sum_j A[i][j]*x[j] ---
    vpxor   ymm0, ymm0
    xorl    r10d, r10d
    # Vector part
    cmpl    r10d, r11d
    jge     .Ldot_scl_start
.Ldot_vec:
    vmovupd ymm1, [rdx + r10*8]
    vmovupd ymm2, [rcx + r10*8]
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    addl    r10d, 4
    cmpl    r10d, r11d
    jl      .Ldot_vec

    # Sum lanes of ymm0
    vextractf128 xmm1, ymm0, 1
    vextractf128 xmm2, ymm0, 0
    vaddpd   xmm1, xmm1, xmm2
    vshufpd  xmm2, xmm1, xmm1, 1
    vaddpd   xmm1, xmm1, xmm2
    vextractf128 xmm3, xmm1, 0

.Ldot_scl_start:
    # Scalar part
    cmpl    r10d, rsi
    jge     .Lstore_tmp
.Ldot_scl:
    vmulsd  xmm1, [rdx + r10*8], [rcx + r10*8]
    vaddsd  xmm3, xmm3, xmm1
    incl    r10d
    cmpl    r10d, rsi
    jl      .Ldot_scl

.Lstore_tmp:
    vmovsd  [r9], xmm3

    # --- Update y[j] += A[i][j] * s ---
    # Load s into a ymm register (broadcast scalar to 4 lanes)
    # We stored s to [r9], so load from there
    vmovsd  xmm1, [r9]
    vextractf128 xmm2, xmm1, 0
    # Broadcast: set all 4 lanes
    vinsertf128 ymm0, ymm0, xmm2, 1  # This won't work as I need

    # Actually, let me broadcast properly:
    # ymm0 = [s, s, s, s]
    vmovsd  xmm1, [r9]
    vextractf128 xmm2, xmm1, 0   # xmm2 = [s, 0]
    vshufpd  xmm3, xmm2, xmm2, 0  # xmm3 = [s, s, s, s] (low 128)
    # Hmm, vshufpd with control 00: elements 0,0 -> [e0, e0, e0, e0]? No.
    # vshufpd dst, src1, src2, imm8
    # imm8=0: dst = [src1.e0, src2.e0, src1.e1, src2.e1]
    # So vshufpd xmm3, xmm2, xmm2, 0 -> [xmm2.e0, xmm2.e0, xmm2.e1, xmm2.e1] = [s, s, 0, 0]
    # That's not right. Let me think.

    # xmm2 = [s, 0] (only low element is s, high is 0 or garbage)
    # I want [s, s] in a 128-bit register, then duplicate to 256.
    # Actually, for vmovupd 4-doubles broadcast, I can use vbroadcastsd.
    
    vbroadcastsd ymm0, [r9]   # ymm0 = [s, s, s, s]

    # Vector update: j = 0..n_vec-1 step 4
    xorl    r10d, r10d
    cmpl    r10d, r11d
    jge     .Lupdate_scl_start
.Lupdate_vec:
    vmovupd ymm1, [rdx + r10*8]      # A[i][j..j+3]
    vmulpd  ymm1, ymm1, ymm0         # * s
    vaddpd  ymm1, ymm1, [r8 + r10*8] # + y[j..j+3]
    vmovupd [r8 + r10*8], ymm1       # store back
    addl    r10d, 4
    cmpl    r10d, r11d
    jl      .Lupdate_vec

.Lupdate_scl_start:
    # Scalar update
    cmpl    r10d, rsi
    jge     .Ladvance_row
.Lupdate_scl:
    vmulsd  xmm1, [rdx + r10*8], xmm1  # No, I need to load s scalar
    # Let me reload s as scalar
    vmovsd  xmm1, [r9]
    vmulsd  xmm1, xmm1, [rdx + r10*8]
    vaddsd  [r8 + r10*8], [r8 + r10*8], xmm1
    incl    r10d
    cmpl    r10d, rsi
    jl      .Lupdate_scl

.Ladvance_row:
    # Advance pointers
    movq    rax, rsi
    imulq   rax, rax, 8          # 8*n bytes
    addq    rdx, rax             # A[i+1]
    addq    r9, 8                # tmp[i+1]
    decq    rdi
    jnz     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size atax, .-atax
