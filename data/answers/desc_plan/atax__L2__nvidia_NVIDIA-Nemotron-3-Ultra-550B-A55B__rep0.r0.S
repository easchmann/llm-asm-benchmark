.section .text
.global atax
.type atax, @function

atax:
    # Prologue: save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Register assignment per System V ABI
    # m   = rdi -> r12
    # n   = rsi -> r13
    # A   = rdx -> r14
    # x   = rcx -> r15
    # y   = r8  -> rbx
    # tmp = r9  (caller-saved, keep in r9)
    mov     %rdi, %r12        # m
    mov     %rsi, %r13        # n
    mov     %rdx, %r14        # A
    mov     %rcx, %r15        # x
    mov     %r8,  %rbx        # y
    # r9 = tmp

    # Precompute n*8 (row stride in bytes) and n*8 - 32 (vector loop limit)
    lea     (%r13,%r13,4), %r11   # r11 = n * 5? Wait, need n*8.
    # Better: lea (%r13,%r13,3), %r11 -> n*4? Let's do shift.
    # Actually: lea (%r13,%r13), %r11 -> n*2; then shl $3, %r11 -> n*8? No.
    # Simpler: mov %r13, %r11; shl $3, %r11
    mov     %r13, %r11
    shl     $3, %r11              # r11 = n8 = n * 8
    mov     %r11, %r10
    sub     $32, %r10             # r10 = n8_minus_32 = n*8 - 32

    # ------------------------------------------------------------
    # Step 1: tmp = A * x   (tmp length m)
    # ------------------------------------------------------------
    xor     %rcx, %rcx            # i = 0
.Louter1:
    cmp     %rcx, %r12
    jge     .Lstep2               # done with all rows

    # row pointer = A + i * n8
    mov     %r14, %rax            # base A
    mov     %rcx, %rdx
    imul    %r11, %rdx            # rdx = i * n8
    add     %rdx, %rax            # rax = &A[i*n]

    # tmp[i] address
    lea     (%r9,%rcx,8), %rdx    # rdx = &tmp[i]

    # Vector dot product accumulator = 0
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r8, %r8              # byte offset j = 0

.Lvec1:
    cmp     %r8, %r10             # j <= n8-32 ? (signed)
    jg      .Lscalar1_prep
    vmovupd (%rax,%r8), %ymm1     # load A row segment
    vmovupd (%r15,%r8), %ymm2     # load x segment
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $32, %r8
    jmp     .Lvec1

# Horizontal reduction of ymm0 -> scalar in xmm3
.Lscalar1_prep:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    vmovsd       %xmm0, %xmm3     # xmm3 = sum so far

    # Remainder loop (scalar)
    shr     $3, %r8               # convert byte offset to index
.Lscalar1:
    cmp     %r8, %r13
    jge     .Lstore_tmp
    vmovsd  (%rax,%r8,8), %xmm1
    vmovsd  (%r15,%r8,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    inc     %r8
    jmp     .Lscalar1

.Lstore_tmp:
    vmovsd  %xmm3, (%rdx)         # tmp[i] = dot product

    inc     %rcx
    jmp     .Louter1

# ------------------------------------------------------------
# Step 2: y = A^T * tmp   (y length n)
# First zero y
# ------------------------------------------------------------
.Lstep2:
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r8, %r8
.Lzero_vec:
    cmp     %r8, %r10
    jg      .Lzero_scalar_prep
    vmovupd %ymm0, (%rbx,%r8)
    add     $32, %r8
    jmp     .Lzero_vec

.Lzero_scalar_prep:
    shr     $3, %r8
.Lzero_scalar:
    cmp     %r8, %r13
    jge     .Lstep2_outer
    vmovsd  %xmm0, (%rbx,%r8,8)
    inc     %r8
    jmp     .Lzero_scalar

# Outer loop over rows i = 0 .. m-1 (rank-1 update y += tmp[i] * row_i)
.Lstep2_outer:
    xor     %rcx, %rcx            # i = 0
.Louter2:
    cmp     %rcx, %r12
    jge     .Ldone

    # Broadcast tmp[i] to ymm3
    vmovsd  (%r9,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm3     # ymm3 = tmp[i] in all lanes

    # row pointer = A + i * n8
    mov     %r14, %rax
    mov     %rcx, %rdx
    imul    %r11, %rdx
    add     %rdx, %rax            # rax = &A[i*n]

    # Vector loop over columns j = 0 .. n-1 step 4
    xor     %r8, %r8
.Lvec2:
    cmp     %r8, %r10
    jg      .Lscalar2_prep
    vmovupd (%rbx,%r8), %ymm0     # load y[j:j+3]
    vmovupd (%rax,%r8), %ymm1     # load row[j:j+3]
    vmulpd  %ymm3, %ymm1, %ymm1   # scale by tmp[i]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%r8)     # store back
    add     $32, %r8
    jmp     .Lvec2

# Remainder loop (scalar)
.Lscalar2_prep:
    shr     $3, %r8
.Lscalar2:
    cmp     %r8, %r13
    jge     .Lnext_i
    vmovsd  (%rbx,%r8,8), %xmm0   # y[j]
    vmovsd  (%rax,%r8,8), %xmm1   # A[i,j]
    vmulsd  %xmm3, %xmm1, %xmm1   # xmm3 = tmp[i] (low lane of ymm3)
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%r8,8)
    inc     %r8
    jmp     .Lscalar2

.Lnext_i:
    inc     %rcx
    jmp     .Louter2

# ------------------------------------------------------------
# Epilogue
# ------------------------------------------------------------
.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size atax, .-atax
