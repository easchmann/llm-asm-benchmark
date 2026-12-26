# mm2 — D(i,l) = beta*D(i,l) + sum_j tmp(i,j)*C(j,l),  tmp(i,j) = alpha*sum_k A(i,k)*B(k,j)
# GNU assembler, AT&T syntax, System V x86-64.
# Uses AVX/AVX2 (vmovupd, vbroadcastsd, vmulpd/vaddpd, vmulsd/vaddsd, vpxor). No AVX-512, no FMA, no calls.
#
# Register plan:
#   r10 = ni   rsi = nj   rcx = nl   stack slot (%rsp) = nk
#   rbx = B (phase1) -> D row walker (phase2)
#   rbp = frame pointer (stack args at 16/24/32(%rbp))
#   r12 = C   r13 = B-row / C-row walker   r14 = tmp row walker
#   r15 = nj*8 (phase1) / nl*8 (phase2)    r9  = tmp base
#   rax, rdx, r8, r11 = scratch / offsets / limits
#   ymm0 = alpha (phase1) / accumulator (phase2)
#   ymm1 = accumulator (phase1) / beta broadcast (phase2)
#   ymm2 = broadcast element, ymm3/ymm4/ymm5 = temporaries

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp

    mov  %rdi, %r10              # r10 = ni
    mov  %rdx, (%rsp)            # save nk
    mov  %r9,  %rax              # rax = A element walker (walks whole A)
    mov  %r8,  %r9               # r9 = tmp base
    mov  16(%rbp), %rbx          # rbx = B
    mov  24(%rbp), %r12          # r12 = C

    vbroadcastsd %xmm0, %ymm0    # ymm0 = alpha

    mov  %rsi, %r8
    and  $-4, %r8
    shl  $3, %r8                 # r8 = (nj & ~3) * 8  (vector limit)
    mov  %rsi, %r15
    shl  $3, %r15                # r15 = nj*8           (full row limit)

    mov  %r9,  %r14              # r14 = tmp row walker
    mov  %r10, %rdi              # rdi = row counter

# ---------- Phase 1: tmp(i,:) = alpha * sum_k A(i,k)*B(k,:) ----------
.Lrow1:
    mov  %rbx, %r13              # r13 = B row walker (reset each row)
    # zero tmp row
    xor  %r11, %r11
.Lzvec:
    cmp  %r8, %r11
    jae  .Lztail
    vpxor %ymm1, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%r11)
    add  $32, %r11
    jmp  .Lzvec
.Lztail:
    vpxor %xmm3, %xmm3, %xmm3
.Lzscr:
    cmp  %r15, %r11
    jae  .Lkinit
    vmovsd %xmm3, (%r14,%r11)
    add  $8, %r11
    jmp  .Lzscr
.Lkinit:
    mov  (%rsp), %rdx            # rdx = nk
.Lkloop:
    vbroadcastsd (%rax), %ymm2   # ymm2 = A(i,k)
    xor  %r11, %r11
.Lvjvec:
    cmp  %r8, %r11
    jae  .Lvjtail
    vmovupd (%r14,%r11), %ymm1
    vmulpd (%r13,%r11), %ymm2, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%r11)
    add  $32, %r11
    jmp  .Lvjvec
.Lvjtail:
    cmp  %r15, %r11
    jae  .Lkend
    vmovsd (%r14,%r11), %xmm3
    vmulsd (%r13,%r11), %xmm2, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3
    vmovsd %xmm3, (%r14,%r11)
    add  $8, %r11
    jmp  .Lvjtail
.Lkend:
    add  %r15, %r13              # next B row
    add  $8, %rax                # next A element
    dec  %rdx
    jne  .Lkloop

    # scale tmp row by alpha
    xor  %r11, %r11
.Lavec:
    cmp  %r8, %r11
    jae  .Latail
    vmovupd (%r14,%r11), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%r11)
    add  $32, %r11
    jmp  .Lavec
.Latail:
    cmp  %r15, %r11
    jae  .Lrow1end
    vmovsd (%r14,%r11), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r14,%r11)
    add  $8, %r11
    jmp  .Latail
.Lrow1end:
    add  %r15, %r14              # next tmp row
    dec  %rdi
    jne  .Lrow1

# ---------- Phase 2: D(i,:) = beta*D(i,:) + tmp(i,:)*C ----------
    mov  %r9,  %r14              # reset tmp row walker to tmp base
    mov  32(%rbp), %rbx          # rbx = D
    mov  %rcx, %r15
    shl  $3, %r15                # r15 = nl*8
    vbroadcastsd %xmm1, %ymm1    # ymm1 = beta
    mov  %rcx, %r8
    and  $-4, %r8
    shl  $3, %r8                 # r8 = (nl & ~3) * 8  (vector limit)
    mov  %r10, %rdi              # rdi = row counter

.Lrow2:
    xor  %r11, %r11
.Llvec:
    cmp  %r8, %r11
    jae  .Lltail
    vmovupd (%rbx,%r11), %ymm0   # ymm0 = D(i,l..l+3)
    vmulpd %ymm1, %ymm0, %ymm0   # * beta
    mov  %r12, %r13              # r13 = C row 0
    xor  %rax, %rax              # rax = j*8
    mov  %rsi, %rdx
    shl  $3, %rdx                # limit = nj*8
.Ljvec:
    vbroadcastsd (%r14,%rax), %ymm2   # ymm2 = tmp(i,j)
    vmulpd (%r13,%r11), %ymm2, %ymm3  # tmp(i,j) * C(j,l..l+3)
    vaddpd %ymm3, %ymm0, %ymm0
    add  $8, %rax
    add  %r15, %r13              # next C row
    cmp  %rdx, %rax
    jb   .Ljvec
    vmovupd %ymm0, (%rbx,%r11)
    add  $32, %r11
    jmp  .Llvec
.Lltail:
    cmp  %r15, %r11
    jae  .Lrow2end
    vmovsd (%rbx,%r11), %xmm4    # scalar accumulator for one tail column
    vmulsd %xmm1, %xmm4, %xmm4   # * beta
    mov  %r12, %r13
    xor  %rax, %rax
    mov  %rsi, %rdx
    shl  $3, %rdx
.Ljscr:
    vmovsd (%r14,%rax), %xmm3         # tmp(i,j)
    vmulsd (%r13,%r11), %xmm3, %xmm5  # tmp(i,j) * C(j,l)
    vaddsd %xmm5, %xmm4, %xmm4
    add  $8, %rax
    add  %r15, %r13
    cmp  %rdx, %rax
    jb   .Ljscr
    vmovsd %xmm4, (%rbx,%r11)
    add  $8, %r11
    jmp  .Lltail
.Lrow2end:
    add  %r15, %rbx              # next D row
    mov  %rsi, %rdx
    shl  $3, %rdx
    add  %rdx, %r14              # next tmp row
    dec  %rdi
    jne  .Lrow2

    vzeroupper
    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size mm2, . - mm2
