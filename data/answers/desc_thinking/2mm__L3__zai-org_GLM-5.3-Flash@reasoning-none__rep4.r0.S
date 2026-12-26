/* call-id: 719911 */
# mm2.S - 2mm style kernel
#
#   tmp = alpha * (A * B)        A: ni x nk,  B: nk x nj,  tmp: ni x nj
#   D   = beta  * D + tmp * C    C: nj x nl,  D: ni x nl
#
# All matrices row-major: element (i,j) of an r x c matrix is at ptr[i*c + j].
# D is updated as D = beta*D + (alpha*A*B)*C; tmp is scratch space.
#
# GNU assembler, AT&T syntax, x86-64 System V ABI.
# Uses only AVX (plus SSE-level scalar double ops). No AVX-512, no calls.

    .text
    .globl mm2
    .type  mm2, @function
    .p2align 4

mm2:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $56, %rsp

    # Args: rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta
    #       r8=tmp r9=A ; stack: B=16(%rbp) C=24(%rbp) D=32(%rbp)

    mov    %rdi, -72(%rbp)          # save ni for phase 2
    mov    %rcx, -80(%rbp)          # save nl for phase 2
    vmovsd   %xmm0, -56(%rbp)       # spill alpha
    vmovsd   %xmm1, -64(%rbp)       # spill beta
    vmovddup -56(%rbp), %ymm15      # ymm15 = alpha in all 4 lanes
    vmovddup -64(%rbp), %ymm13      # ymm13 = beta  in all 4 lanes

    mov  %rsi, %r14                 # r14 = nj
    mov  %rdx, %r15                 # r15 = nk
    mov  %r9,  %r13                 # r13 = A row pointer (starts at A)
    mov  %r8,  %r12                 # r12 = tmp row pointer (starts at tmp)
    mov  16(%rbp), %rbx             # rbx = B base
    mov  %rdi, %r10                 # r10 = ni (row counter)
    mov  %r14, %r9
    and  $-4, %r9                   # r9 = nj & ~3 (vector part length)

# ---------------- Phase 1: tmp = alpha * (A * B) ----------------
.Li1:
    # k == 0: tmp_row[j] = (alpha*A[i,0]) * B[0,j]
    vmovddup (%r13), %ymm2
    vmulpd   %ymm15, %ymm2, %ymm2   # broadcast(alpha*A[i,0])
    mov      %rbx, %rdx             # rdx = B row 0
    xor      %rax, %rax
.Lk0v:
    cmp      %r9, %rax
    jae      .Lk0t
    vmulpd   (%rdx,%rax,8), %ymm2, %ymm0
    vmovupd  %ymm0, (%r12,%rax,8)
    add      $4, %rax
    jmp      .Lk0v
.Lk0t:
    cmp      %r14, %rax
    jae      .Lk0d
    vmovsd   (%rdx,%rax,8), %xmm0
    vmulsd   %xmm2, %xmm0, %xmm0
    vmovsd   %xmm0, (%r12,%rax,8)
    inc      %rax
    jmp      .Lk0t
.Lk0d:
    # k = 1 .. nk-1: tmp_row[j] += (alpha*A[i,k]) * B[k,j]
    mov      $1, %r11
.Lkk:
    cmp      %r15, %r11
    jae      .Lkd
    vmovddup (%r13,%r11,8), %ymm2
    vmulpd   %ymm15, %ymm2, %ymm2   # broadcast(alpha*A[i,k])
    mov      %r11, %rdx
    imul     %r14, %rdx
    lea      (%rbx,%rdx,8), %rdx    # rdx = B + k*nj
    xor      %rax, %rax
.Lkv:
    cmp      %r9, %rax
    jae      .Lkt
    vmulpd   (%rdx,%rax,8), %ymm2, %ymm0
    vaddpd   (%r12,%rax,8), %ymm0, %ymm0
    vmovupd  %ymm0, (%r12,%rax,8)
    add      $4, %rax
    jmp      .Lkv
.Lkt:
    cmp      %r14, %rax
    jae      .Lkn
    vmovsd   (%rdx,%rax,8), %xmm0
    vmulsd   %xmm2, %xmm0, %xmm0
    vaddsd   (%r12,%rax,8), %xmm0, %xmm0
    vmovsd   %xmm0, (%r12,%rax,8)
    inc      %rax
    jmp      .Lkt
.Lkn:
    inc      %r11
    jmp      .Lkk
.Lkd:
    lea      (%r13,%r15,8), %r13    # advance A row pointer by nk
    lea      (%r12,%r14,8), %r12    # advance tmp row pointer by nj
    dec      %r10
    jnz      .Li1

# ---------------- Phase 2: D = beta*D + tmp * C ----------------
    mov    -72(%rbp), %r10          # r10 = ni
    mov    -80(%rbp), %r15          # r15 = nl
    mov    24(%rbp), %r13           # r13 = C base
    mov    32(%rbp), %rbx           # rbx = D row pointer (starts at D)
    mov    %r8,  %r12               # r12 = tmp row pointer (starts at tmp)
    mov    %r14, %rcx
    shl    $3, %rcx                 # rcx = nj*8 (tmp row stride)
    mov    %r15, %rsi
    shl    $3, %rsi                 # rsi = nl*8 (C/D row stride)
    mov    %r15, %r9
    and    $-4, %r9                 # r9 = nl & ~3 (vector part length)

.Li2:
    xor      %rax, %rax
.Lj2:
    cmp      %r9, %rax
    jae      .Ljt
    vmovupd  (%rbx,%rax,8), %ymm0   # D chunk
    vmulpd   %ymm13, %ymm0, %ymm0   # acc = beta * D
    xor      %r11, %r11
    mov      %r13, %rdx             # rdx = C row 0
.Lk2:
    cmp      %r14, %r11
    jae      .Lk2d
    vmovddup (%r12,%r11,8), %ymm1   # broadcast(tmp[i,k])
    vmulpd   (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd   %ymm1, %ymm0, %ymm0
    add      %rsi, %rdx             # next C row
    inc      %r11
    jmp      .Lk2
.Lk2d:
    vmovupd  %ymm0, (%rbx,%rax,8)
    add      $4, %rax
    jmp      .Lj2
.Ljt:
    cmp      %r15, %rax
    jae      .Lrd
    vmovsd   (%rbx,%rax,8), %xmm0   # D element
    vmulsd   %xmm13, %xmm0, %xmm0   # acc = beta * D[j]
    xor      %r11, %r11
    mov      %r13, %rdx
.Lks:
    cmp      %r14, %r11
    jae      .Lksd
    vmovsd   (%r12,%r11,8), %xmm1   # tmp[i,k]
    vmulsd   (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0
    add      %rsi, %rdx             # next C row
    inc      %r11
    jmp      .Lks
.Lksd:
    vmovsd   %xmm0, (%rbx,%rax,8)
    inc      %rax
    jmp      .Ljt
.Lrd:
    add      %rsi, %rbx             # next D row
    add      %rcx, %r12             # next tmp row
    dec      %r10
    jnz      .Li2

    vzeroupper
    add  $56, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

.size mm2, .-mm2
