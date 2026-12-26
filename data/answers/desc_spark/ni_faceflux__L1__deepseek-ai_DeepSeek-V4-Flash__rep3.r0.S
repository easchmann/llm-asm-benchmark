### x86-64 AT&T assembly implementation of ni_faceflux ###

.text
.globl ni_faceflux

# Function signature:
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid, 
#                  double tiny, double smalldens, double smallpres, double cvisc, double *flux)

ni_faceflux:
    # ---------- Prologue ----------
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $192, %rsp          # local storage

    # Arguments:
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8  = flux

    movq    %rdi, -8(%rbp)      # n
    movq    %rsi, -16(%rbp)     # q
    movq    %rdx, -24(%rbp)     # shock
    movq    %rcx, -32(%rbp)     # hybrid
    movsd   %xmm0, -40(%rbp)    # tiny
    movsd   %xmm1, -48(%rbp)    # smalldens
    movsd   %xmm2, -56(%rbp)    # smallpres
    movsd   %xmm3, -64(%rbp)    # cvisc
    movq    %r8, -72(%rbp)      # flux

    # Allocate arrays:
    # flat[n+2] (cells -1..n) -> -96(%rbp) (aligned 16)
    # left[n+2][7] -> via stack
    # right[n+2][7] -> via stack
    # We'll use heap-like allocation via rsp adjustment.
    
    movq    -8(%rbp), %rax
    addq    $2, %rax             # n+2
    imulq   $7, %rax, %r10       # (n+2)*7
    shlq    $3, %r10             # *8 bytes
    addq    %r10, %r10           # double for left and right
    subq    %r10, %rsp
    movq    %rsp, %r11           # base for left array
    addq    %r10, %r11           # base for right array (top of allocation)

    # We'll store: 
    # r12 = flat base (size n+2)
    # r13 = left base (size (n+2)*7)
    # r14 = right base (size (n+2)*7)
    
    movq    -8(%rbp), %rax
    addq    $2, %rax
    shlq    $3, %rax
    subq    %rax, %rsp
    movq    %rsp, %r12           # flat

    # Left/right arrays already placed:
    movq    %r11, %r13           # left base
    addq    %r10, %r13           # skip to right? Actually we had r11 at start of left, then right at start+size.
    # Let's recalc cleanly:
    # r13 = left base, r14 = right base
    movq    %rsp, %rax
    addq    %rax, %r10? // no, r10 already size for both left+right.
    # Fix: simpler: allocate one big block and set pointers.
    
    # Re-plan:
    # We need left[(n+2)*7] and right[(n+2)*7] doubles.
    # We'll allocate both in one block: size = 16 * (n+2)*7 bytes.
    movq    -8(%rbp), %rax
    addq    $2, %rax
    imulq   $7, %rax
    shlq    $4, %rax             # *16 (for two)
    subq    %rax, %rsp
    movq    %rsp, %r13           # left
    addq    %rax, %r13           # this moves to end+? 
    # Better: 
    movq    -8(%rbp), %rax
    addq    $2, %rax
    imulq   $7, %rax
    shlq    $3, %rax             # size of one array in bytes
    movq    %rsp, %r13           # left base
    leaq    (%r13,%rax), %r14    # right base

    # ---------- Step 1: Compute flat coefficients ----------
    # for c = -1 .. n (inclusive)
    movq    -8(%rbp), %rcx
    addq    $2, %rcx             # count = n+2
    xorl    %edi, %edi           # index i = 0 corresponds to cell -1
flat_loop:
    cmpq    %rcx, %rdi
    jge     flat_done

    # Compute cell index c = i-1
    movq    %rdi, %r9
    subq    $1, %r9              # c

    # Access q for cells c-1, c, c+1, c-2, c+2 for pressure (index 4)
    # q[7*(cell+3) + 4]
    leaq    -3(%r9), %rax        # c-1 -> cell+2? We'll compute offset.
    # We'll use helper: offset = 7*(cell+3)+4.
    # cell value: q + 7*((cell)+3)*8 + 4*8 = q + 56*(cell+3) + 32

    movq    -16(%rbp), %rbx      # q base
    # cell c-1:
    movq    %r9, %rax
    subq    $1, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $4, %rax
    movsd   (%rbx,%rax,8), %xmm4   # p[c-1]

    # cell c+1:
    movq    %r9, %rax
    addq    $1, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $4, %rax
    movsd   (%rbx,%rax,8), %xmm5   # p[c+1]

    subsd   %xmm4, %xmm5
    andpd   .Labsmask(%rip), %xmm5
    movsd   %xmm5, -80(%rbp)      # d1

    # cell c-2:
    movq    %r9, %rax
    subq    $2, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $4, %rax
    movsd   (%rbx,%rax,8), %xmm4   # p[c-2]

    # cell c+2:
    movq    %r9, %rax
    addq    $2, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $4, %rax
    movsd   (%rbx,%rax,8), %xmm5   # p[c+2]

    subsd   %xmm4, %xmm5
    andpd   .Labsmask(%rip), %xmm5
    movsd   %xmm5, -88(%rbp)      # d2

    # b = d1 / max(d2, 1e-99)
    movsd   -88(%rbp), %xmm6
    movsd   .L1e99(%rip), %xmm7
    maxsd   %xmm7, %xmm6
    movsd   -80(%rbp), %xmm5
    divsd   %xmm6, %xmm5
    movsd   %xmm5, -96(%rbp)      # b

    # z = d1 / (gamma[c] * p[c])
    # gamma is index 5
    movq    %r9, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $5, %rax
    movsd   (%rbx,%rax,8), %xmm6   # gamma[c]
    movq    %r9, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $4, %rax
    movsd   (%rbx,%rax,8), %xmm7   # p[c]
    mulsd   %xmm6, %xmm7
    movsd   -80(%rbp), %xmm5
    divsd   %xmm7, %xmm5
    movsd   %xmm5, -104(%rbp)     # z

    # a = max(0, min(1, (0.85 - b)/0.10))
    movsd   .L0p85(%rip), %xmm5
    subsd   -96(%rbp), %xmm5
    divsd   .L0p10(%rip), %xmm5
    movsd   .Lone(%rip), %xmm6
    minsd   %xmm6, %xmm5
    xorps   %xmm7, %xmm7
    maxsd   %xmm7, %xmm5
    movsd   %xmm5, -112(%rbp)     # a

    # g = 1
    movsd   .Lone(%rip), %xmm5
    movsd   %xmm5, -120(%rbp)     # g

    # if u[c+1] < u[c]   (u = index 1)
    movq    %r9, %rax
    addq    $1, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $1, %rax
    movsd   (%rbx,%rax,8), %xmm4   # u[c+1]
    movq    %r9, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $1, %rax
    movsd   (%rbx,%rax,8), %xmm5   # u[c]
    comisd  %xmm5, %xmm4
    jae     skip_g_update

    # g = max(a, min(1, (0.75 - z)/0.50))
    movsd   .L0p75(%rip), %xmm6
    subsd   -104(%rbp), %xmm6
    divsd   .L0p50(%rip), %xmm6
    movsd   .Lone(%rip), %xmm7
    minsd   %xmm7, %xmm6
    movsd   -112(%rbp), %xmm7
    maxsd   %xmm7, %xmm6
    movsd   %xmm6, -120(%rbp)

skip_g_update:
    # flat[c] = min(1, g)
    movsd   .Lone(%rip), %xmm6
    movsd   -120(%rbp), %xmm5
    minsd   %xmm6, %xmm5
    movsd   %xmm5, (%r12,%rdi,8)   # flat[i]

    incq    %rdi
    jmp     flat_loop
flat_done:

    # ---------- Step 2: Face states (left/right) ----------
    # for c = -1 .. n
    movq    -8(%rbp), %rcx
    addq    $2, %rcx
    xorl    %edi, %edi
state_loop:
    cmpq    %rcx, %rdi
    jge     state_done

    movq    %rdi, %r9
    subq    $1, %r9              # c

    # for k = 0..6
    xorl    %r10d, %r10d         # k
var_loop:
    cmpl    $7, %r10d
    jge     var_done

    # Load s0..s4 = q[7*(c-2+3)+k] etc.
    # cells: c-2, c-1, c, c+1, c+2
    movq    -16(%rbp), %rbx
    # helper: address = q + 7*((cell+3))*8 + k*8
    # cell = c + offset

    # s0 = c-2 -> cell index c+1? Actually c-2 + 3 = c+1
    movq    %r9, %rax
    subq    $2, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    %r10, %rax
    movsd   (%rbx,%rax,8), %xmm0   # s0

    # s1 = c-1
    movq    %r9, %rax
    subq    $1, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    %r10, %rax
    movsd   (%rbx,%rax,8), %xmm1   # s1

    # s2 = c
    movq    %r9, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    %r10, %rax
    movsd   (%rbx,%rax,8), %xmm2   # s2

    # s3 = c+1
    movq    %r9, %rax
    addq    $1, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    %r10, %rax
    movsd   (%rbx,%rax,8), %xmm3   # s3

    # s4 = c+2
    movq    %r9, %rax
    addq    $2, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    %r10, %rax
    movsd   (%rbx,%rax,8), %xmm4   # s4

    # Compute R1,R2,R3
    # R1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd   %xmm0, %xmm5
    addsd   %xmm0, %xmm5          # 2*s0
    movsd   .Lseven(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   .Leleven(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lsix(%rip), %xmm5
    movsd   %xmm5, -128(%rbp)     # R1

    # R2 = (-s1 + 5*s2 + 2*s3)/6
    movsd   %xmm1, %xmm5
    negsd   %xmm5
    movsd   .Lfive(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lsix(%rip), %xmm5
    movsd   %xmm5, -136(%rbp)     # R2

    # R3 = (2*s2 + 5*s3 - s4)/6
    movsd   %xmm2, %xmm5
    addsd   %xmm2, %xmm5          # 2*s2
    movsd   .Lfive(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm4, %xmm5
    divsd   .Lsix(%rip), %xmm5
    movsd   %xmm5, -144(%rbp)     # R3

    # L1 = (-s0 + 5*s1 + 2*s2)/6
    negsd   %xmm0, %xmm5
    movsd   .Lfive(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lsix(%rip), %xmm5
    movsd   %xmm5, -152(%rbp)     # L1

    # L2 = (2*s1 + 5*s2 - s3)/6
    movsd   %xmm1, %xmm5
    addsd   %xmm1, %xmm5
    movsd   .Lfive(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm3, %xmm5
    divsd   .Lsix(%rip), %xmm5
    movsd   %xmm5, -160(%rbp)     # L2

    # L3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd   .Leleven(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   .Lseven(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm4, %xmm6
    addsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lsix(%rip), %xmm5
    movsd   %xmm5, -168(%rbp)     # L3

    # Compute b1,b2,b3
    # b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 0.25 * (s0 - 4*s1 + 3*s2)^2
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm1, %xmm6          # 2*s1
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5          # square
    movsd   .L13div12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm0, %xmm7
    movsd   %xmm1, %xmm8
    shlq    $2, %xmm8? no use scalar.
    # We'll just use scalar SSE2:
    movsd   %xmm0, %xmm7
    movsd   %xmm1, %xmm8
    addsd   %xmm1, %xmm8
    addsd   %xmm1, %xmm8
    addsd   %xmm1, %xmm8          # 4*s1
    subsd   %xmm8, %xmm7
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8          # 3*s2
    addsd   %xmm8, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   .L0p25(%rip), %xmm6
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, -176(%rbp)     # b1

    # b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 0.25 * (s1 - s3)^2
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .L13div12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   .L0p25(%rip), %xmm6
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, -184(%rbp)     # b2

    # b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 0.25 * (3*s2 - 4*s3 + s4)^2
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .L13div12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm7
    addsd   %xmm2, %xmm7
    addsd   %xmm2, %xmm7          # 3*s2
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8          # 4*s3
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   .L0p25(%rip), %xmm6
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, -192(%rbp)     # b3

    # tau = |b1 - b3|
    movsd   -176(%rbp), %xmm5
    subsd   -192(%rbp), %xmm5
    andpd   .Labsmask(%rip), %xmm5
    movsd   %xmm5, -200(%rbp)     # tau

    # ck = 1 + tau/(bk + 1e-36)
    # For k=1,2,3
    # c1
    movsd   -176(%rbp), %xmm5
    addsd   .L1e36(%rip), %xmm5
    movsd   -200(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lone(%rip), %xmm6
    movsd   %xmm6, -208(%rbp)     # c1
    # c2
    movsd   -184(%rbp), %xmm5
    addsd   .L1e36(%rip), %xmm5
    movsd   -200(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lone(%rip), %xmm6
    movsd   %xmm6, -216(%rbp)     # c2
    # c3
    movsd   -192(%rbp), %xmm5
    addsd   .L1e36(%rip), %xmm5
    movsd   -200(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lone(%rip), %xmm6
    movsd   %xmm6, -224(%rbp)     # c3

    # Right weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3, then normalize
    movsd   .L0p1(%rip), %xmm5
    mulsd   -208(%rbp), %xmm5
    movsd   .L0p6(%rip), %xmm6
    mulsd   -216(%rbp), %xmm6
    movsd   .L0p3(%rip), %xmm7
    mulsd   -224(%rbp), %xmm7
    # sum
    movsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8
    # r = (w1*R1 + w2*R2 + w3*R3)/sum
    mulsd   -128(%rbp), %xmm5
    mulsd   -136(%rbp), %xmm6
    mulsd   -144(%rbp), %xmm7
    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5
    divsd   %xmm8, %xmm5
    movsd   %xmm5, -232(%rbp)     # r

    # Left weights: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3
    movsd   .L0p3(%rip), %xmm5
    mulsd   -208(%rbp), %xmm5
    movsd   .L0p6(%rip), %xmm6
    mulsd   -216(%rbp), %xmm6
    movsd   .L0p1(%rip), %xmm7
    mulsd   -224(%rbp), %xmm7
    movsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8
    mulsd   -152(%rbp), %xmm5
    mulsd   -160(%rbp), %xmm6
    mulsd   -168(%rbp), %xmm7
    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5
    divsd   %xmm8, %xmm5
    movsd   %xmm5, -240(%rbp)     # l

    # apply flat: l = flat[c]*l + (1-flat[c])*s2
    movsd   (%r12,%rdi,8), %xmm6   # flat[c]
    movsd   .Lone(%rip), %xmm7
    subsd   %xmm6, %xmm7          # 1-flat
    mulsd   -240(%rbp), %xmm6
    mulsd   %xmm2, %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, -240(%rbp)

    # r = flat[c]*r + (1-flat[c])*s2
    movsd   (%r12,%rdi,8), %xmm6
    movsd   .Lone(%rip), %xmm7
    subsd   %xmm6, %xmm7
    mulsd   -232(%rbp), %xmm6
    mulsd   %xmm2, %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, -232(%rbp)

    # Check (r - s2)*(s2 - l) <= 0
    movsd   -232(%rbp), %xmm5
    subsd   %xmm2, %xmm5          # r - s2
    movsd   %xmm2, %xmm6
    subsd   -240(%rbp), %xmm6     # s2 - l
    mulsd   %xmm6, %xmm5
    xorps   %xmm7, %xmm7
    comisd  %xmm7, %xmm5
    ja      skip_clamp
    # then l = s2, r = s2
    movsd   %xmm2, -240(%rbp)
    movsd   %xmm2, -232(%rbp)
skip_clamp:

    # Store left/right for this c,k
    # left[c][k] = l
    movq    %rdi, %rax
    imulq   $7, %rax
    addq    %r10, %rax
    movsd   -240(%rbp), %xmm5
    movsd   %xmm5, (%r13,%rax,8)
    # right[c][k] = r
    movsd   -232(%rbp), %xmm5
    movsd   %xmm5, (%r14,%rax,8)

    incq    %r10
    jmp     var_loop
var_done:

    # After all k, apply rho=max(rho, smalldens) and p=max(p, smallpres) for left/right
    # rho is index 0, p is index 4
    movq    %rdi, %rax
    imulq   $7, %rax
    # left rho
    movsd   (%r13,%rax,8), %xmm5
    movsd   -48(%rbp), %xmm6
    maxsd   %xmm6, %xmm5
    movsd   %xmm5, (%r13,%rax,8)
    # left p
    leaq    4(%rax), %rbx
    movsd   (%r13,%rbx,8), %xmm5
    movsd   -56(%rbp), %xmm6
    maxsd   %xmm6, %xmm5
    movsd   %xmm5, (%r13,%rbx,8)
    # right rho
    movsd   (%r14,%rax,8), %xmm5
    maxsd   %xmm6, %xmm5   # smalldens already in xmm6
    movsd   %xmm5, (%r14,%rax,8)
    # right p
    leaq    4(%rax), %rbx
    movsd   (%r14,%rbx,8), %xmm5
    movsd   -56(%rbp), %xmm6
    maxsd   %xmm6, %xmm5
    movsd   %xmm5, (%r14,%rbx,8)

    incq    %rdi
    jmp     state_loop
state_done:

    # ---------- Step 3 & 4: Riemann flux + viscosity ----------
    # for f = 0 .. n
    movq    -8(%rbp), %rcx
    xorl    %edi, %edi
flux_loop:
    cmpq    %rcx, %rdi
    jge     flux_done

    # L = right[f-1], R = left[f]
    # Note: f-1 leads to index -1: we have right[-1] at index 0 in our arrays (since we stored c=-1 as index 0)
    movq    %rdi, %r9            # f
    # right[f-1] index = (f-1) +1? Actually we stored c=-1 as index0, so cell c -> index c+1.
    # So right[f-1] index = (f-1)+1 = f
    # left[f] index = f+1
    movq    %r9, %r10            # index for right = f
    leaq    1(%r9), %r11         # index for left = f+1

    # Load primitive state from left/right arrays (just indices 0..6)
    # We'll put L in xmm0..xmm6, R in xmm8..xmm14 (using 7 regs)
    # L state = right[f-1] = (%r14, index r10)
    movq    %r10, %rax
    imulq   $7, %rax
    movsd   (%r14,%rax,8), %xmm0   # rho_L
    movsd   8(%r14,%rax,8), %xmm1  # u_L
    movsd   16(%r14,%rax,8), %xmm2 # v_L
    movsd   24(%r14,%rax,8), %xmm3 # w_L
    movsd   32(%r14,%rax,8), %xmm4 # p_L
    movsd   40(%r14,%rax,8), %xmm5 # gamma_L
    movsd   48(%r14,%rax,8), %xmm6 # re_L

    # R state = left[f] index r11
    movq    %r11, %rax
    imulq   $7, %rax
    movsd   (%r13,%rax,8), %xmm8   # rho_R
    movsd   8(%r13,%rax,8), %xmm9  # u_R
    movsd   16(%r13,%rax,8), %xmm10# v_R
    movsd   24(%r13,%rax,8), %xmm11# w_R
    movsd   32(%r13,%rax,8), %xmm12# p_R
    movsd   40(%r13,%rax,8), %xmm13# gamma_R
    movsd   48(%r13,%rax,8), %xmm14# re_R

    # Check min(rhoL,rhoR,pL,pR) < tiny
    movsd   -40(%rbp), %xmm15     # tiny
    movsd   %xmm0, %xmm7
    minsd   %xmm8, %xmm7
    minsd   %xmm4, %xmm7
    minsd   %xmm12, %xmm7
    comisd  %xmm15, %xmm7
    jb      zero_flux

    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd   %xmm5, %xmm7
    mulsd   %xmm4, %xmm7
    divsd   %xmm0, %xmm7
    sqrtsd  %xmm7, %xmm7
    movsd   %xmm7, -248(%rbp)     # c_L

    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd   %xmm13, %xmm7
    mulsd   %xmm12, %xmm7
    divsd   %xmm8, %xmm7
    sqrtsd  %xmm7, %xmm7
    movsd   %xmm7, -256(%rbp)     # c_R

    # SL = min(u_L - c_L, u_R - c_R)
    movsd   %xmm1, %xmm7
    subsd   -248(%rbp), %xmm7    # u_L - c_L
    movsd   %xmm9, %xmm15
    subsd   -256(%rbp), %xmm15   # u_R - c_R
    minsd   %xmm15, %xmm7
    movsd   %xmm7, -264(%rbp)     # SL

    # SR = max(u_L + c_L, u_R + c_R)
    movsd   %xmm1, %xmm7
    addsd   -248(%rbp), %xmm7    # u_L + c_L
    movsd   %xmm9, %xmm15
    addsd   -256(%rbp), %xmm15   # u_R + c_R
    maxsd   %xmm15, %xmm7
    movsd   %xmm7, -272(%rbp)     # SR

    # Build U_L, F_L, U_R, F_R (all scalar)
    # U_L = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, 0.5*rhoL*(uL^2+vL^2+wL^2)+reL)
    movsd   %xmm0, -280(%rbp)    # rhoL
    movsd   %xmm0, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, -288(%rbp)    # rhoL*uL
    movsd   %xmm0, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, -296(%rbp)    # rhoL*vL
    movsd   %xmm0, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, -304(%rbp)    # rhoL*wL
    # energy: 0.5*rho*(u^2+v^2+w^2)+re
    movsd   %xmm1, %xmm7
    mulsd   %xmm1, %xmm7         # uL^2
    movsd   %xmm2, %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm7
    movsd   %xmm3, %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm7
    mulsd   %xmm0, %xmm7
    mulsd   .L0p5(%rip), %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, -312(%rbp)    # U_L[4]

    # F_L = U_L * uL, then F_L[1] += pL, F_L[4] = (U_L[4]+pL)*uL
    movsd   -280(%rbp), %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, -320(%rbp)    # F_L0
    movsd   -288(%rbp), %xmm7
    mulsd   %xmm1, %xmm7
    addsd   %xmm4, %xmm7
    movsd   %xmm7, -328(%rbp)    # F_L1
    movsd   -296(%rbp), %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, -336(%rbp)    # F_L2
    movsd   -304(%rbp), %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, -344(%rbp)    # F_L3
    movsd   -312(%rbp), %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, -352(%rbp)    # F_L4

    # Similarly U_R, F_R
    movsd   %xmm8, -360(%rbp)    # rhoR
    movsd   %xmm8, %xmm7
    mulsd   %xmm9, %xmm7
    movsd   %xmm7, -368(%rbp)    # rhoR*uR
    movsd   %xmm8, %xmm7
    mulsd   %xmm10, %xmm7
    movsd   %xmm7, -376(%rbp)    # rhoR*vR
    movsd   %xmm8, %xmm7
    mulsd   %xmm11, %xmm7
    movsd   %xmm7, -384(%rbp)    # rhoR*wR
    movsd   %xmm9, %xmm7
    mulsd   %xmm9, %xmm7
    movsd   %xmm10, %xmm15
    mulsd   %xmm10, %xmm15
    addsd   %xmm15, %xmm7
    movsd   %xmm11, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   %xmm15, %xmm7
    mulsd   %xmm8, %xmm7
    mulsd   .L0p5(%rip), %xmm7
    addsd   %xmm14, %xmm7
    movsd   %xmm7, -392(%rbp)    # U_R[4]

    movsd   -360(%rbp), %xmm7
    mulsd   %xmm9, %xmm7
    movsd   %xmm7, -400(%rbp)
    movsd   -368(%rbp), %xmm7
    mulsd   %xmm9, %xmm7
    addsd   %xmm12, %xmm7
    movsd   %xmm7, -408(%rbp)
    movsd   -376(%rbp), %xmm7
    mulsd   %xmm9, %xmm7
    movsd   %xmm7, -416(%rbp)
    movsd   -384(%rbp), %xmm7
    mulsd   %xmm9, %xmm7
    movsd   %xmm7, -424(%rbp)
    movsd   -392(%rbp), %xmm7
    addsd   %xmm12, %xmm7
    mulsd   %xmm9, %xmm7
    movsd   %xmm7, -432(%rbp)

    # Check hybrid
    cmpq    $0, -32(%rbp)
    je      not_hybrid
    # check shock[cell f-1] or shock[cell f]
    # shock array has n+2 elements for cells -1..n, index = cell+1
    # cell f-1 -> index f, cell f -> index f+1
    movq    -24(%rbp), %rbx
    movq    (%rbx,%r9,8), %rax     # shock[f-1] (index f)
    testq   %rax, %rax
    jne     hybrid_yes
    movq    8(%rbx,%r9,8), %rax    # shock[f] (index f+1)
    testq   %rax, %rax
    je      not_hybrid
hybrid_yes:
    # Hybrid flux
    movsd   -264(%rbp), %xmm7     # SL
    xorps   %xmm15, %xmm15
    comisd  %xmm15, %xmm7
    ja      use_FL
    movsd   -272(%rbp), %xmm7     # SR
    comisd  %xmm15, %xmm7
    jb      use_FR
    # else weighted: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    # We'll compute componentwise.
    # We'll use stack temp for result.
    # For each v=0..4
    xorl    %r15d, %r15d
    movq    %r15, %r8store? Use a loop.
    # We'll unroll for clarity.
    # component 0
    movsd   -272(%rbp), %xmm0
    mulsd   -320(%rbp), %xmm0      # SR*F_L0
    movsd   -264(%rbp), %xmm1
    mulsd   -400(%rbp), %xmm1      # SL*F_R0
    subsd   %xmm1, %xmm0
    movsd   -272(%rbp), %xmm1
    mulsd   -264(%rbp), %xmm1      # SR*SL
    movsd   -360(%rbp), %xmm2
    subsd   -280(%rbp), %xmm2      # U_R0 - U_L0
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   -272(%rbp), %xmm1
    subsd   -264(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8,%rdi,8)   # flux[5*f+0]

    # component 1
    movsd   -272(%rbp), %xmm0
    mulsd   -328(%rbp), %xmm0
    movsd   -264(%rbp), %xmm1
    mulsd   -408(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -272(%rbp), %xmm1
    mulsd   -264(%rbp), %xmm1
    movsd   -368(%rbp), %xmm2
    subsd   -288(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   -272(%rbp), %xmm1
    subsd   -264(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%r8,%rdi,8)

    # component 2
    movsd   -272(%rbp), %xmm0
    mulsd   -336(%rbp), %xmm0
    movsd   -264(%rbp), %xmm1
    mulsd   -416(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -272(%rbp), %xmm1
    mulsd   -264(%rbp), %xmm1
    movsd   -376(%rbp), %xmm2
    subsd   -296(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   -272(%rbp), %xmm1
    subsd   -264(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%r8,%rdi,8)

    # component 3
    movsd   -272(%rbp), %xmm0
    mulsd   -344(%rbp), %xmm0
    movsd   -264(%rbp), %xmm1
    mulsd   -424(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -272(%rbp), %xmm1
    mulsd   -264(%rbp), %xmm1
    movsd   -384(%rbp), %xmm2
    subsd   -304(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   -272(%rbp), %xmm1
    subsd   -264(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%r8,%rdi,8)

    # component 4
    movsd   -272(%rbp), %xmm0
    mulsd   -352(%rbp), %xmm0
    movsd   -264(%rbp), %xmm1
    mulsd   -432(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -272(%rbp), %xmm1
    mulsd   -264(%rbp), %xmm1
    movsd   -392(%rbp), %xmm2
    subsd   -312(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   -272(%rbp), %xmm1
    subsd   -264(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r8,%rdi,8)

    jmp     after_viscosity

use_FL:
    # F = F_L
    movsd   -320(%rbp), %xmm0
    movsd   %xmm0, (%r8,%rdi,8)
    movsd   -328(%rbp), %xmm0
    movsd   %xmm0, 8(%r8,%rdi,8)
    movsd   -336(%rbp), %xmm0
    movsd   %xmm0, 16(%r8,%rdi,8)
    movsd   -344(%rbp), %xmm0
    movsd   %xmm0, 24(%r8,%rdi,8)
    movsd   -352(%rbp), %xmm0
    movsd   %xmm0, 32(%r8,%rdi,8)
    jmp     after_viscosity

use_FR:
    # F = F_R
    movsd   -400(%rbp), %xmm0
    movsd   %xmm0, (%r8,%rdi,8)
    movsd   -408(%rbp), %xmm0
    movsd   %xmm0, 8(%r8,%rdi,8)
    movsd   -416(%rbp), %xmm0
    movsd   %xmm0, 16(%r8,%rdi,8)
    movsd   -424(%rbp), %xmm0
    movsd   %xmm0, 24(%r8,%rdi,8)
    movsd   -432(%rbp), %xmm0
    movsd   %xmm0, 32(%r8,%rdi,8)
    jmp     after_viscosity

not_hybrid:
    # Standard HLLC
    movsd   -264(%rbp), %xmm7     # SL
    xorps   %xmm15, %xmm15
    comisd  %xmm15, %xmm7
    jae     use_FL   # if SL >= 0

    movsd   -272(%rbp), %xmm7     # SR
    comisd  %xmm15, %xmm7
    jb      use_FR   # if SR < 0

    # HLLC: compute lm, rm, qs, ps
    movsd   %xmm0, %xmm7          # rho_L
    movsd   -264(%rbp), %xmm8
    subsd   %xmm1, %xmm8          # SL - uL
    mulsd   %xmm7, %xmm8          # lm
    movsd   %xmm8, -440(%rbp)

    movsd   %xmm8, %xmm7          # rm = rho_R*(SR-uR)
    movsd   %xmm9, %xmm8
    movsd   -272(%rbp), %xmm9
    subsd   %xmm9, %xmm8? Actually SR-uR: SR - uR
    movsd   -272(%rbp), %xmm8
    subsd   %xmm9, %xmm8
    mulsd   %xmm8, %xmm7? No, use xmm8.
    # For clarity:
    movsd   %xmm8, %xmm7
    movsd   -272(%rbp), %xmm8
    subsd   %xmm9, %xmm8          # SR - uR
    mulsd   %xmm8, %xmm7          # rm = rho_R * (SR - uR)
    movsd   %xmm7, -448(%rbp)

    # qs = (rm*uR - lm*uL + pL - pR) / (rm - lm)
    movsd   -448(%rbp), %xmm7
    mulsd   %xmm9, %xmm7          # rm*uR
    movsd   -440(%rbp), %xmm8
    mulsd   %xmm1, %xmm8          # lm*uL
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7          # + pL
    subsd   %xmm12, %xmm7         # - pR
    movsd   -448(%rbp), %xmm8
    subsd   -440(%rbp), %xmm8     # rm - lm
    divsd   %xmm8, %xmm7
    movsd   %xmm7, -456(%rbp)     # qs

    # ps = lm*(qs - uL) + pL
    movsd   -440(%rbp), %xmm8
    movsd   -456(%rbp), %xmm7
    subsd   %xmm1, %xmm7          # qs - uL
    mulsd   %xmm7, %xmm8
    addsd   %xmm4, %xmm8
    movsd   %xmm8, -464(%rbp)     # ps

    # Select K, S
    xorps   %xmm15, %xmm15
    comisd  %xmm15, -456(%rbp)
    jb      use_R
    # K=L, S=SL
    movsd   %xmm0, %xmm7          # rho_K = rhoL
    movsd   %xmm1, %xmm8          # u_K = uL
    movsd   %xmm2, %xmm9          # v_K = vL
    movsd   %xmm3, %xmm10         # w_K = wL
    movsd   %xmm4, %xmm11         # p_K = pL
    movsd   -312(%rbp), %xmm12    # U_K[4] = U_L[4]
    movsd   -264(%rbp), %xmm13    # S = SL
    jmp     hllc_compute
use_R:
    movsd   %xmm8, %xmm7          # rho_K = rhoR
    movsd   %xmm9, %xmm8          # u_K = uR
    movsd   %xmm10, %xmm9         # v_K = vR
    movsd   %xmm11, %xmm10        # w_K = wR
    movsd   %xmm12, %xmm11        # p_K = pR
    movsd   -392(%rbp), %xmm12    # U_K[4] = U_R[4]
    movsd   -272(%rbp), %xmm13    # S = SR

hllc_compute:
    # nk = S - u_K, dk = S - qs
    movsd   %xmm13, %xmm14
    subsd   %xmm8, %xmm14         # nk
    movsd   %xmm13, %xmm15
    subsd   -456(%rbp), %xmm15    # dk

    # Us components:
    # Us0 = rho_K * nk / dk
    movsd   %xmm7, %xmm0
    mulsd   %xmm14, %xmm0
    divsd   %xmm15, %xmm0
    movsd   %xmm0, -472(%rbp)     # Us0

    # Us1 = Us0 * qs
    movsd   %xmm0, %xmm1
    mulsd   -456(%rbp), %xmm1
    movsd   %xmm1, -480(%rbp)

    # Us2 = U_K[2] * nk / dk   (U_K[2] = rho_K * v_K)
    movsd   %xmm7, %xmm2
    mulsd   %xmm9, %xmm2         # rho_K * v_K
    mulsd   %xmm14, %xmm2
    divsd   %xmm15, %xmm2
    movsd   %xmm2, -488(%rbp)

    # Us3 = U_K[3] * nk / dk
    movsd   %xmm7, %xmm3
    mulsd   %xmm10, %xmm3
    mulsd   %xmm14, %xmm3
    divsd   %xmm15, %xmm3
    movsd   %xmm3, -496(%rbp)

    # Us4 = (U_K[4]*nk + ps*qs - p_K*u_K) / dk
    movsd   %xmm12, %xmm4
    mulsd   %xmm14, %xmm4
    movsd   -464(%rbp), %xmm5
    mulsd   -456(%rbp), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm11, %xmm5
    mulsd   %xmm8, %xmm5         # p_K * u_K
    subsd   %xmm5, %xmm4
    divsd   %xmm15, %xmm4
    movsd   %xmm4, -504(%rbp)

    # F = F_K + S*(Us - U_K)
    # Need U_K components: rhoK, rhoK*uK, rhoK*vK, rhoK*wK, U_K[4]
    movsd   %xmm7, %xmm0          # rhoK
    movsd   %xmm7, %xmm1
    mulsd   %xmm8, %xmm1          # rhoK*uK
    movsd   %xmm7, %xmm2
    mulsd   %xmm9, %xmm2
    movsd   %xmm7, %xmm3
    mulsd   %xmm10, %xmm3

    # F_L or F_R already stored in -320..-352 or -400..-432; we use that as F_K (depends on K)
    # We'll just pick from left if K=L else right.
    # But we don't have flag; we can store F_L in -320 etc., F_R in -400 etc.
    # We'll duplicate both and then select.
    # For simplicity, we will reconstruct F_K and then compute F.

    # Actually, easiest: write final F into flux directly.
    # We'll compute componentwise:
    # flux0 = F_K0 + S*(Us0 - U_K0)
    # F_K0 = rhoK*uK
    # U_K0 = rhoK
    movsd   -320(%rbp), %xmm0    # F_L0
    movsd   -400(%rbp), %xmm1    # F_R0
    # choose based on K: if used left, take xmm0 else xmm1
    # We'll set a flag in r15: 0=left, 1=right
    # Our earlier branch can set, but we lost it. Let's just precompute both and later overwrite.
    # To save time, we'll branch again based on qs sign at this point (already did)
    # We'll re-test: qs >=0 -> left else right
    xorps   %xmm15, %xmm15
    comisd  %xmm15, -456(%rbp)
    jb      use_R2
    # left:
    movsd   -320(%rbp), %xmm0   # F_K0
    movsd   %xmm7, %xmm1        # U_K0
    jmp     calc_flux0
use_R2:
    movsd   -400(%rbp), %xmm0
    movsd   %xmm8, %xmm1        # U_K0 = rhoR? No, we need rhoK, which we stored in xmm7 earlier.
    # Actually we kept xmm7 = rhoK. Use that.
    movsd   %xmm7, %xmm1
calc_flux0:
    movsd   -472(%rbp), %xmm2   # Us0
    subsd   %xmm1, %xmm2        # Us0 - U_K0
    movsd   %xmm13, %xmm3       # S
    mulsd   %xmm3, %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%r8,%rdi,8)

    # flux1 = F_K1 + S*(Us1 - U_K1)
    # F_K1 = rhoK*uK*uK + pK = (rhoK*uK)*uK + pK
    # We can use stored F_L1/F_R1.
    # U_K1 = rhoK*uK
    # Choose again
    xorps   %xmm15, %xmm15
    comisd  %xmm15, -456(%rbp)
    jb      use_R3
    movsd   -328(%rbp), %xmm0
    movsd   %xmm1, %xmm2        # U_K1 = rhoK*uK (we have rhoK in xmm7, uK in xmm8)
    mulsd   %xmm8, %xmm2
    jmp     calc_flux1
use_R3:
    movsd   -408(%rbp), %xmm0
    movsd   %xmm7, %xmm2
    mulsd   %xmm9? no, u_K is xmm8
    mulsd   %xmm8, %xmm2
calc_flux1:
    movsd   -480(%rbp), %xmm3
    subsd   %xmm2, %xmm3
    mulsd   %xmm13, %xmm3
    addsd   %xmm0, %xmm3
    movsd   %xmm3, 8(%r8,%rdi,8)

    # flux2 = F_K2 + S*(Us2 - U_K2)
    # F_K2 = rhoK*uK*vK, U_K2 = rhoK*vK
    xorps   %xmm15, %xmm15
    comisd  %xmm15, -456(%rbp)
    jb      use_R4
    movsd   -336(%rbp), %xmm0
    movsd   %xmm7, %xmm1
    mulsd   %xmm9, %xmm1        # rhoK*vK
    jmp     calc_flux2
use_R4:
    movsd   -416(%rbp), %xmm0
    movsd   %xmm7, %xmm1
    mulsd   %xmm10, %xmm1
calc_flux2:
    movsd   -488(%rbp), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm13, %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, 16(%r8,%rdi,8)

    # flux3
    xorps   %xmm15, %xmm15
    comisd  %xmm15, -456(%rbp)
    jb      use_R5
    movsd   -344(%rbp), %xmm0
    movsd   %xmm7, %xmm1
    mulsd   %xmm10, %xmm1
    jmp     calc_flux3
use_R5:
    movsd   -424(%rbp), %xmm0
    movsd   %xmm7, %xmm1
    mulsd   %xmm11, %xmm1
calc_flux3:
    movsd   -496(%rbp), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm13, %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, 24(%r8,%rdi,8)

    # flux4
    xorps   %xmm15, %xmm15
    comisd  %xmm15, -456(%rbp)
    jb      use_R6
    movsd   -352(%rbp), %xmm0
    movsd   %xmm12, %xmm1       # U_K[4]
    jmp     calc_flux4
use_R6:
    movsd   -432(%rbp), %xmm0
    movsd   %xmm12, %xmm1
calc_flux4:
    movsd   -504(%rbp), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm13, %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, 32(%r8,%rdi,8)

    jmp     after_viscosity

zero_flux:
    # Zero all components
    movq    $0, (%r8,%rdi,8)
    movq    $0, 8(%r8,%rdi,8)
    movq    $0, 16(%r8,%rdi,8)
    movq    $0, 24(%r8,%rdi,8)
    movq    $0, 32(%r8,%rdi,8)

after_viscosity:
    # ---------- Step 4: Artificial viscosity ----------
    # if cvisc != 0
    movsd   -64(%rbp), %xmm15
    xorps   %xmm14, %xmm14
    ucomisd %xmm14, %xmm15
    je      skip_visc

    # nu = cvisc * max(u_A - u_B, 0)
    # A = cell f-1, B = cell f
    # q[7*((f-1)+3)+1] and q[7*((f)+3)+1]
    movq    -16(%rbp), %rbx
    movq    %r9, %rax
    subq    $1, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $1, %rax
    movsd   (%rbx,%rax,8), %xmm0   # u_A
    movq    %r9, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $1, %rax
    movsd   (%rbx,%rax,8), %xmm1   # u_B
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2           # u_A - u_B
    xorps   %xmm3, %xmm3
    maxsd   %xmm3, %xmm2
    mulsd   -64(%rbp), %xmm2       # nu
    movsd   %xmm2, -512(%rbp)

    # Build C_A and C_B (5-vectors) from q
    # C_X = (rho, rho*u, rho*v, rho*w, 0.5*rho*(u^2+v^2+w^2)+re)
    # A: cell f-1
    movq    %r9, %rax
    subq    $1, %rax
    addq    $3, %rax
    imulq   $7, %rax
    # rho, u, v, w, re indices 0,1,2,3,6
    movsd   (%rbx,%rax,8), %xmm0    # rho_A
    movsd   8(%rbx,%rax,8), %xmm1   # u_A
    movsd   16(%rbx,%rax,8), %xmm2  # v_A
    movsd   24(%rbx,%rax,8), %xmm3  # w_A
    movsd   48(%rbx,%rax,8), %xmm4  # re_A
    # C_A0
    movsd   %xmm0, -520(%rbp)
    # C_A1
    movsd   %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, -528(%rbp)
    # C_A2
    movsd   %xmm0, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, -536(%rbp)
    # C_A3
    movsd   %xmm0, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, -544(%rbp)
    # C_A4
    movsd   %xmm1, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm0, %xmm5
    mulsd   .L0p5(%rip), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, -552(%rbp)

    # B: cell f
    movq    %r9, %rax
    addq    $3, %rax
    imulq   $7, %rax
    movsd   (%rbx,%rax,8), %xmm0    # rho_B
    movsd   8(%rbx,%rax,8), %xmm1   # u_B
    movsd   16(%rbx,%rax,8), %xmm2  # v_B
    movsd   24(%rbx,%rax,8), %xmm3  # w_B
    movsd   48(%rbx,%rax,8), %xmm4  # re_B
    # C_B0
    movsd   %xmm0, -560(%rbp)
    # C_B1
    movsd   %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, -568(%rbp)
    # C_B2
    movsd   %xmm0, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, -576(%rbp)
    # C_B3
    movsd   %xmm0, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, -584(%rbp)
    # C_B4
    movsd   %xmm1, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm0, %xmm5
    mulsd   .L0p5(%rip), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, -592(%rbp)

    # F += nu*(C_A - C_B) for each component
    movsd   -512(%rbp), %xmm7       # nu
    # comp0
    movsd   -520(%rbp), %xmm0
    subsd   -560(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   (%r8,%rdi,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8,%rdi,8)

    movsd   -528(%rbp), %xmm0
    subsd   -568(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   8(%r8,%rdi,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%r8,%rdi,8)

    movsd   -536(%rbp), %xmm0
    subsd   -576(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   16(%r8,%rdi,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%r8,%rdi,8)

    movsd   -544(%rbp), %xmm0
    subsd   -584(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   24(%r8,%rdi,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%r8,%rdi,8)

    movsd   -552(%rbp), %xmm0
    subsd   -592(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   32(%r8,%rdi,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%r8,%rdi,8)

skip_visc:
    incq    %rdi
    jmp     flux_loop
flux_done:

    # ---------- Epilogue ----------
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# Constants
.section .rodata
.align 8
.Labsmask:  .quad 0x7fffffffffffffff
.L1e99:     .double 1e-99
.L0p85:     .double 0.85
.L0p10:     .double 0.10
.Lone:      .double 1.0
.L0p75:     .double 0.75
.L0p50:     .double 0.50
.Lseven:    .double 7.0
.Leleven:   .double 11.0
.Lsix:      .double 6.0
.Lfive:     .double 5.0
.L13div12:  .double 1.0833333333333333
.L0p25:     .double 0.25
.L1e36:     .double 1e-36
.L0p1:      .double 0.1
.L0p3:      .double 0.3
.L0p6:      .double 0.6
.L0p5:      .double 0.5
