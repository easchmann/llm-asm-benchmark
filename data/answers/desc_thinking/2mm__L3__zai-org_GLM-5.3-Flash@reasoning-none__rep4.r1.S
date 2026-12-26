/* call-id: 297198 */
# mm2.S - 2mm style kernel
#
#   tmp = alpha * (A * B)        A: ni x nk,  B: nk x nj,  tmp: ni x nj
#   D   = beta * D + tmp * C     C: nj x nl,  D: ni x nl
#
# All matrices row-major: element (i,j) of an r x c matrix is at ptr[i*c + j].
# D is updated in place; tmp is scratch.  No AVX-512, no calls.
#
# IMPORTANT: every element broadcast uses VBROADCASTSD with a 64-bit source.
# VMOVDUP with an m256 source is wrong here: it puts the 1st double into
# lanes 0/1 but the 3rd double into lanes 2/3, and fetches 32 bytes (which
# may run past the row or into unrelated stack memory).
#
# GNU assembler, AT&T syntax, x86-64 System V ABI.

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
    sub  $16, %rsp

    # Args: rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta
    #       r8=tmp r9=A ; stack: B=16(%rbp) C=24(%rbp) D=32(%rbp)

    vmovsd       %xmm0, (%rsp)          # spill alpha (8 bytes)
    vmovsd       %xmm1, 8(%rsp)         # spill beta  (8 bytes)
    vbroadcastsd (%rsp),  %ymm15         # ymm15 = alpha in all 4 lanes
    vbroadcastsd 8(%rsp), %ymm13         # ymm13 = beta  in all 4 lanes

    mov  %rsi, %r14                      # r14 = nj
    mov  %rdx, %r15                      # r15 = nk
    mov  %r9,  %r13                      # r13 = A row pointer (starts at A)
    mov  %r8,  %r12                      # r12 = tmp row pointer (starts at tmp)
    mov  16(%rbp), %rbx                  # rbx = B base
    mov  %rdi, %r10                      # r10 = ni (row counter)
    mov  %r14, %r9
    and  $-4, %r9                        # r9 = nj & ~3 (vector part length)

# ---------------- Phase 1: tmp = alpha * (A * B) ----------------
.Li1:
    # k == 0: tmp_row[j] = (alpha*A[i,0]) * B[0,j]
    vbroadcastsd (%r13), %ymm2           # broadcast A[i,0]
    vmulpd   %ymm15, %ymm2, %ymm2        # broadcast(alpha*A[i,0])
    mov      %rbx, %rdx                  # rdx = B row 0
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
    vbroadcastsd (%r13,%r11,8), %ymm2    # broadcast A[i,k]
    vmulpd   %ymm15, %ymm2, %ymm2        # broadcast(alpha*A[i,k])
    mov      %r11, %rdx
    imul     %r14, %rdx
    lea      (%rbx,%rdx,8), %rdx         # rdx = B + k*nj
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
    lea      (%r13,%r15,8), %r13         # advance A row pointer by nk
    lea      (%r12,%r14,8), %r12         # advance tmp row pointer by nj
    dec      %r10
    jnz      .Li1

# ---------------- Phase 2: D = beta*D + tmp * C ----------------
    # rdi still = ni, rcx still = nl, r8 still = tmp base, r14 = nj.
    mov     %rdi, %r10                   # r10 = ni (row counter)
    mov     %rcx, %r15                   # r15 = nl
    mov     24(%rbp), %r13               # r13 = C base
    mov     32(%rbp), %rbx               # rbx = D row pointer (starts at D)
    mov     %r8,  %r12                   # r12 = tmp row pointer (starts at tmp)
    mov     %r15, %r9
    and     $-4, %r9                     # r9 = nl & ~3 (vector part length)

.Li2:
    # Pass A: scale the whole D row by beta.
    xor      %rax, %rax
.Lb2v:
    cmp      %r9, %rax
    jae      .Lb2t
    vmovupd  (%rbx,%rax,8), %ymm0        # D chunk
    vmulpd   %ymm13, %ymm0, %ymm0        # * beta
    vmovupd  %ymm0, (%rbx,%rax,8)
    add      $4, %rax
    jmp      .Lb2v
.Lb2t:
    cmp      %r15, %rax
    jae      .Lc2
    vmovsd   (%rbx,%rax,8), %xmm0
    vmulsd   %xmm13, %xmm0, %xmm0
    vmovsd   %xmm0, (%rbx,%rax,8)
    inc      %rax
    jmp      .Lb2t

    # Pass B: D_row[j] += tmp[i,k] * C[k,j] for k = 0 .. nj-1.
.Lc2:
    xor      %r11, %r11
.Lk2:
    cmp      %r14, %r11
    jae      .Lkd2
    vbroadcastsd (%r12,%r11,8), %ymm2    # broadcast(tmp[i,k])
    mov      %r11, %rdx
    imul     %r15, %rdx
    lea      (%r13,%rdx,8), %rdx         # rdx = C + k*nl
    xor      %rax, %rax
.Ljv:
    cmp      %r9, %rax
    jae      .Ljt2
    vmulpd   (%rdx,%rax,8), %ymm2, %ymm0
    vaddpd   (%rbx,%rax,8), %ymm0, %ymm0
    vmovupd  %ymm0, (%rbx,%rax,8)
    add      $4, %rax
    jmp      .Ljv
.Ljt2:
    cmp      %r15, %rax
    jae      .Lkn2
    vmovsd   (%rdx,%rax,8), %xmm0        # C[k,j]
    vmulsd   %xmm2, %xmm0, %xmm0
    vaddsd   (%rbx,%rax,8), %xmm0, %xmm0
    vmovsd   %xmm0, (%rbx,%rax,8)
    inc      %rax
    jmp      .Ljt2
.Lkn2:
    inc      %r11
    jmp      .Lk2
.Lkd2:
    lea      (%r12,%r14,8), %r12         # next tmp row
    lea      (%rbx,%r15,8), %rbx         # next D row
    dec      %r10
    jnz      .Li2

    vzeroupper
    add  $16, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

.size mm2, .-mm2
.section .note.GNU-stack,"",@progbits
