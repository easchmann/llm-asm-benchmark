# mm2 — PolyBench-style 2MM kernel
# GNU assembler, AT&T syntax, x86-64 System V, no calls.
# tmp = alpha * A(ni x nk) * B(nk x nj)
# D   = beta * D + tmp(ni x nj) * C(nj x nl)
#
# Stack frame plan (after "push rbp; mov %rsp,%rbp"):
#   rbp+16 = B, rbp+24 = C, rbp+32 = D (stack arguments)
# Frame locals (rbp-8 .. rbp-88):
#   -8  ni      -16 nj      -24 nk      -32 nl
#   -40 alpha   -48 beta    -56 tmp     -64 A
#   -72 B       -80 C       -88 D
# Constants in registers:
#   rbx = nj, xmm15 = alpha (low lane), xmm14 = beta (low lane), ymm5 = 0
#   rsi = per-phase row stride in bytes (nk*8 in phase 1, nl*8 in phase 2)
# Loop scheme (both phases), for a row of length N (4 doubles = 32B per step):
#   vector part: elements [0, (N & ~3)) walked with running pointers vs. end
#   scalar tail: remaining (N & 3) elements, one double at a time

    .text
    .globl mm2
    .type  mm2, @function
mm2:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $104, %rsp                 # keeps %rsp 16-byte aligned

    # ---- save arguments ----
    mov    %rdi, -8(%rbp)             # ni
    mov    %rsi, -16(%rbp)            # nj
    mov    %rdx, -24(%rbp)            # nk
    mov    %rcx, -32(%rbp)            # nl
    movsd  %xmm0, -40(%rbp)           # alpha
    movsd  %xmm1, -48(%rbp)           # beta
    mov    %r8, -56(%rbp)             # tmp
    mov    %r9, -64(%rbp)             # A
    mov    16(%rbp), %rax
    mov    %rax, -72(%rbp)            # B
    mov    24(%rbp), %rax
    mov    %rax, -80(%rbp)            # C
    mov    32(%rbp), %rax
    mov    %rax, -88(%rbp)            # D

    mov    -16(%rbp), %rbx            # rbx = nj (row length of tmp)
    movsd  -40(%rbp), %xmm15          # alpha scalar
    movsd  -48(%rbp), %xmm14          # beta scalar
    vxorpd %xmm5, %xmm5, %xmm5        # ymm5 = 0 (full 256b zeroed by VEX rule)

# ======================= PHASE 1: tmp = alpha * A * B =======================
    mov    -64(%rbp), %r15            # running A row base
    mov    -56(%rbp), %r12            # running tmp row base
    mov    -72(%rbp), %r13            # B base (constant)
    mov    -8(%rbp), %r14             # i counter = ni
    mov    -24(%rbp), %rax
    shl    $3, %rax
    mov    %rax, %rsi                 # rsi = nk*8 (A row stride)

.Lp1_i:
    # ---- zero pass over tmp row i: [r12, r12 + nj*8) ----
    mov    %r12, %r8
    lea    (%r12,%rbx,8), %r8         # r8 = tmp row end (scalar bound)
    mov    %rbx, %rax
    and    $-4, %rax
    lea    (%r12,%rax,8), %rdi        # rdi = vector end
    mov    %r12, %r10
.Lp1_zv:
    cmp    %rdi, %r10
    jae    .Lp1_zt
    vmovupd %ymm5, (%r10)
    add    $32, %r10
    jmp    .Lp1_zv
.Lp1_zt:
    cmp    %r8, %r10
    jae    .Lp1_zd
    vmovsd %xmm5, (%r10)
    add    $8, %r10
    jmp    .Lp1_zt
.Lp1_zd:
    # ---- k loop: rdx = B row k, r11 = &A[i,k], rcx = nk ----
    mov    %r13, %rdx
    mov    -24(%rbp), %rcx            # k counter = nk (reloaded per i)
    mov    %r15, %r11                 # r11 = running A element pointer
.Lp1_k:
    vmulsd (%r11), %xmm15, %xmm4      # xmm4 = alpha * A[i,k]
    vbroadcastsd %xmm4, %ymm4         # AVX2 register broadcast -> ymm4
    # inner j loop, vector part (tmp and B advance in lockstep)
    mov    %rbx, %rax
    and    $-4, %rax
    lea    (%rdx,%rax,8), %rdi        # B vector end
    mov    %r12, %r10
    mov    %rdx, %r9
.Lp1_jv:
    cmp    %rdi, %r10
    jae    .Lp1_jt
    vmovupd (%r10), %ymm0
    vmovupd (%r9), %ymm1
    vmulpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r10)
    add    $32, %r10
    add    $32, %r9
    jmp    .Lp1_jv
.Lp1_jt:
    lea    (%rdx,%rbx,8), %rdi        # B row end (scalar bound)
.Lp1_jtl:
    cmp    %r8, %r10                  # r8 = tmp row end
    jae    .Lp1_kd
    vmovsd (%r10), %xmm0
    vmovsd (%r9), %xmm1
    vmulsd %xmm4, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r10)
    add    $8, %r10
    add    $8, %r9
    jmp    .Lp1_jtl
.Lp1_kd:
    lea    (%rdx,%rbx,8), %rdx        # next B row
    add    $8, %r11                   # next A element
    dec    %rcx
    jnz    .Lp1_k
    lea    (%r12,%rbx,8), %r12        # next tmp row
    add    %rsi, %r15                 # next A row (rsi = nk*8)
    dec    %r14
    jnz    .Lp1_i

# ======================= PHASE 2: D = beta*D + tmp*C ========================
    mov    -56(%rbp), %r12            # running tmp row base
    mov    -80(%rbp), %r13            # C base (constant)
    mov    -88(%rbp), %r15            # running D row base
    mov    -8(%rbp), %r14             # i counter = ni
    mov    -32(%rbp), %rax
    shl    $3, %rax
    mov    %rax, %rsi                 # rsi = nl*8 (D row stride, C row length)

.Lp2_i:
    # ---- Step A: scale D row i by beta ----
    mov    %r15, %r8
    lea    (%r15,%rsi,1), %r8         # r8 = D row end
    mov    -32(%rbp), %rax
    and    $-4, %rax
    lea    (%r15,%rax,8), %rdi        # vector end
    mov    %r15, %r9
.Lp2_bv:
    cmp    %rdi, %r9
    jae    .Lp2_bt
    vmovupd (%r9), %ymm0
    vmulpd %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    add    $32, %r9
    jmp    .Lp2_bv
.Lp2_bt:
    cmp    %r8, %r9
    jae    .Lp2_bd
    vmovsd (%r9), %xmm0
    vmulsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm0, (%r9)
    add    $8, %r9
    jmp    .Lp2_bt
.Lp2_bd:
    # ---- Step B: k loop over nj; rdx = C row k, r10 = &tmp[i,k] ----
    mov    %rbx, %rcx                 # k counter = nj
    mov    %r13, %rdx
    mov    %r12, %r10
.Lp2_k:
    vmovsd (%r10), %xmm4              # tmp[i,k]
    vbroadcastsd %xmm4, %ymm4
    mov    -32(%rbp), %rax
    and    $-4, %rax
    lea    (%rdx,%rax,8), %rdi        # C vector end
    mov    %rdx, %r11
    mov    %r15, %r9                  # D row base (r15 stable during k loop)
.Lp2_jv:
    cmp    %rdi, %r9
    jae    .Lp2_jt
    vmovupd (%r9), %ymm0
    vmovupd (%r11), %ymm1
    vmulpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    add    $32, %r9
    add    $32, %r11
    jmp    .Lp2_jv
.Lp2_jt:
    lea    (%rdx,%rsi,1), %rdi        # C row end (nl elements)
.Lp2_jtl:
    cmp    %r8, %r9                   # r8 = D row end (fixed for this i)
    jae    .Lp2_kd
    vmovsd (%r9), %xmm0
    vmovsd (%r11), %xmm1
    vmulsd %xmm4, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r9)
    add    $8, %r9
    add    $8, %r11
    jmp    .Lp2_jtl
.Lp2_kd:
    lea    (%rdx,%rbx,8), %rdx        # next C row (stride nj*8)
    add    $8, %r10                   # next tmp element
    dec    %rcx
    jnz    .Lp2_k
    lea    (%r12,%rbx,8), %r12        # next tmp row
    add    %rsi, %r15                 # next D row (rsi = nl*8)
    dec    %r14
    jnz    .Lp2_i

    vzeroupper
    add    $104, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size mm2, .-mm2
