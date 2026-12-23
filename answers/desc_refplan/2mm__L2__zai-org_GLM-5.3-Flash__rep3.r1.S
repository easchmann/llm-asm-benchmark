# mm2: D = alpha*A*B*C + beta*D  (tmp = alpha*A*B as intermediate)
# GNU assembler, AT&T syntax, System V x86-64, AVX (256-bit, no AVX-512)
#
# Args: ni=rdi, nj=rsi, nk=rdx, nl=rcx, alpha=xmm0, beta=xmm1,
#       tmp=r8, A=r9, B/C/D on the stack.
    .text
    .globl mm2
mm2:
    # --- save callee-saved registers ---
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $24, %rsp
    # Stack layout (offsets from current %rsp):
    #   0(%rsp)  : beta copy (for memory broadcasts)
    #   8(%rsp)  : scratch double (broadcast of alpha*A[i][k])
    #   16(%rsp) : saved ni
    #   24..71   : saved rbp,rbx,r12,r13,r14,r15
    #   72       : return address
    #   80,88,96 : stack args B, C, D
    movq  80(%rsp), %r10       # r10 = B
    movq  88(%rsp), %r11       # r11 = C
    movq  96(%rsp), %r12       # r12 = D
    movq  %rdi, 16(%rsp)       # save ni (rdi is the phase-1 loop counter)
    movq  %rcx, %rbx           # save nl in rbx (rcx is needed as 8*nk)
    vmovsd %xmm1, (%rsp)       # store beta so we can vbroadcastsd (AVX requires mem form)

# =================================================================
# Phase 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
# rdi = ni (counter), rsi = nj, rdx = nk, r8 = tmp base,
# r13 = current tmp row, r14 = current A row, r15 = current B row,
# rbp = k, rax = j, rcx = 8*nk, r11 = 8*nj, r10 = B base, r9 = nj & -4
# =================================================================
    movq %r8,  %r13            # r13 = tmp base (row i of tmp)
    movq %r9,  %r14            # r14 = A base  (row i of A)
    movq %rsi, %r11
    shlq $3, %r11              # r11 = 8*nj   (row stride of tmp and B)
    andq $-4, %r9              # r9 = nj & -4 (vector bound; A base safely in r14)
    movq %rdx, %rcx
    shlq $3, %rcx              # rcx = 8*nk   (row stride of A)

.Lrow1:
    # ---- zero current tmp row ----
    vpxor  %xmm4, %xmm4, %xmm4
    xorl   %eax, %eax
.Lzv:
    cmpq %r9, %rax
    jae  .Lzt
    vmovups %ymm4, (%r13,%rax,8)
    addq $4, %rax
    jmp  .Lzv
.Lzt:
    cmpq %rsi, %rax            # j < nj ?
    jae  .Lzdone
    vmovsd %xmm4, (%r13,%rax,8)
    incq %rax
    jmp  .Lzt
.Lzdone:
    # ---- k loop ----
    movq %r10, %r15            # r15 = B base (row k of B)
    xorl %ebp, %ebp
.Lk:
    cmpq %rdx, %rbp            # k < nk ?
    jae  .Lkdone
    # s = alpha * A[i][k]; broadcast s
    vmulsd (%r14,%rbp,8), %xmm0, %xmm2
    vmovsd %xmm2, 8(%rsp)
    vbroadcastsd 8(%rsp), %ymm2
    # tmp[i][j] += s * B[k][j] over j (vector part)
    xorl %eax, %eax
.Ljv:
    cmpq %r9, %rax
    jae  .Ljt
    vmovups (%r13,%rax,8), %ymm4
    vmulpd (%r15,%rax,8), %ymm2, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovups %ymm4, (%r13,%rax,8)
    addq $4, %rax
    jmp  .Ljv
.Ljt:
    # scalar tail
    cmpq %rsi, %rax
    jae  .Ljdone
    vmovsd (%r13,%rax,8), %xmm4
    vmulsd (%r15,%rax,8), %xmm2, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    incq %rax
    jmp  .Ljt
.Ljdone:
    addq %r11, %r15            # next B row
    incq %rbp
    jmp  .Lk
.Lkdone:
    addq %r11, %r13            # next tmp row
    addq %rcx, %r14            # next A row
    subq $1, %rdi
    jne  .Lrow1

# =================================================================
# Phase 2: D[i][l] = beta*D[i][l] + sum_j tmp[i][j]*C[j][l]
# rdi = ni (restored), rsi = nj (intact), rcx = nl,
# r13 = current tmp row, r14 = current D row, r15 = current C row,
# rbp = j, rax = l, rdx = 8*nl, r10 = 8*nj, r9 = nl & -4, ymm3 = beta
# =================================================================
    movq %rbx, %rcx            # rcx = nl
    movq %rcx, %r9
    andq $-4, %r9              # r9 = nl & -4
    movq %rcx, %rdx
    shlq $3, %rdx              # rdx = 8*nl (row stride of C and D)
    movq %rsi, %r10
    shlq $3, %r10              # r10 = 8*nj (row stride of tmp)
    vbroadcastsd (%rsp), %ymm3 # ymm3 = beta broadcast
    movq 16(%rsp), %rdi        # restore ni
    movq %r8,  %r13            # r13 = tmp base (row i of tmp)
    movq %r12, %r14            # r14 = D base  (row i of D)

.Lrow2:
    # ---- scale current D row by beta ----
    xorl %eax, %eax
.Lsv:
    cmpq %r9, %rax
    jae  .Lst
    vmulpd (%r14,%rax,8), %ymm3, %ymm4
    vmovups %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp  .Lsv
.Lst:
    cmpq %rcx, %rax            # l < nl ?
    jae  .Lsdone
    vmulsd (%r14,%rax,8), %xmm1, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp  .Lst
.Lsdone:
    # ---- j loop ----
    movq %r11, %r15            # r15 = C base (row j of C)
    xorl %ebp, %ebp            # j = 0
.Lj2:
    cmpq %rsi, %rbp            # j < nj ?
    jae  .Lj2done
    vbroadcastsd (%r13,%rbp,8), %ymm2   # broadcast tmp[i][j]
    xorl %eax, %eax            # l = 0
.Ll:
    cmpq %r9, %rax
    jae  .Llt
    vmovups (%r14,%rax,8), %ymm4
    vmulpd (%r15,%rax,8), %ymm2, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovups %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp  .Ll
.Llt:
    # scalar tail
    cmpq %rcx, %rax
    jae  .Lldone
    vmovsd (%r14,%rax,8), %xmm4
    vmulsd (%r15,%rax,8), %xmm2, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp  .Llt
.Lldone:
    addq %rdx, %r15            # next C row
    incq %rbp
    jmp  .Lj2
.Lj2done:
    addq %rdx, %r14            # next D row
    addq %r10, %r13            # next tmp row
    subq $1, %rdi
    jne  .Lrow2

    # --- restore stack and callee-saved registers, return ---
    addq $24, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    vzeroupper
    ret
