# mm3 - chained matrix multiply: G = (A*B) * (C*D), with E = A*B and
# F = C*D as intermediate (scratch) results.
#
# GNU assembler (AT&T syntax), x86-64 Linux, System V calling convention.
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Register arguments: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
# Stack arguments (after push %rbp / mov %rsp,%rbp; first stack arg
# is at rbp+16 because rbp+8 holds the return address):
#   16(%rbp)=A   24(%rbp)=B   32(%rbp)=F
#   40(%rbp)=C   48(%rbp)=D   56(%rbp)=G
#
# Saved size registers: r15=ni rbx=nj r12=nk r13=nl r14=nm
# Loop registers:       r10 = row index i, r9 = inner index k
#                       r8 = OUT row base, rdi = MUL row pointer
#                       rsi, rdx, rax, rcx = scratch
#                       ymm1 = broadcast scalar, ymm2 = temp, xmm0 = zero

    .text
    .globl mm3
    .type mm3,@function

mm3:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp                       # (%rsp) = saved E base pointer

    mov     %rdi, %r15                      # ni
    mov     %rsi, %rbx                      # nj
    mov     %rdx, %r12                      # nk
    mov     %rcx, %r13                      # nl
    mov     %r8,  %r14                      # nm
    mov     %r9,  (%rsp)                    # E base pointer

# ===========================================================================
# E (ni x nj)  =  A (ni x nk) * B (nk x nj)
#   rows      = ni    -> r15
#   inner     = nk    -> r12
#   out cols  = nj    -> rbx
#   MUL = A   (row stride nk)   base 16(%rbp)
#   ACC = B   (row stride nj)   base 24(%rbp)
#   OUT = E   (row stride nj)   base (%rsp)
# ===========================================================================
    xor     %r10d, %r10d                    # i = 0
.L1i:
    cmp     %r15, %r10
    jge     .L1d

    # r8 = E + i*nj (bytes: *8)
    mov     %r10, %rax
    imul    %rbx, %rax
    shl     $3, %rax
    mov     (%rsp), %r8
    add     %rax, %r8                       # r8 = E row i base

    # rdi = A + i*nk
    mov     %r10, %rax
    imul    %r12, %rax
    shl     $3, %rax
    mov     16(%rbp), %rdi
    add     %rax, %rdi                      # rdi = A row i base

    # zero E row i (nj doubles)
    vpxor   %xmm0, %xmm0, %xmm0
    mov     %rbx, %rcx
    mov     %r8, %rsi
.L1z:
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi
    dec     %rcx
    jnz     .L1z

    xor     %r9d, %r9d                      # k = 0
.L1k:
    cmp     %r12, %r9
    jge     .L1n

    vbroadcastsd (%rdi), %ymm1              # A[i][k]

    # rdx = B + k*nj
    mov     %r9, %rax
    imul    %rbx, %rax
    shl     $3, %rax
    mov     24(%rbp), %rdx
    add     %rax, %rdx                      # rdx = B row k base

    mov     %r8, %rsi                       # rsi = E row i base

    # vector loop: floor(nj/4) blocks of 4 doubles
    mov     %rbx, %rcx
    shr     $2, %rcx
    jz      .L1r
.L1v:
    vmovups (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  (%rsi), %ymm2, %ymm2
    vmovups %ymm2, (%rsi)
    add     $32, %rdx
    add     $32, %rsi
    dec     %rcx
    jnz     .L1v

    # scalar remainder: nj & 3 doubles
.L1r:
    mov     %rbx, %rcx
    and     $3, %rcx
    jz      .L1c
.L1s:
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm2
    vaddsd  (%rsi), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)
    add     $8, %rdx
    add     $8, %rsi
    dec     %rcx
    jnz     .L1s

.L1c:
    add     $8, %rdi                        # advance to A[i][k+1]
    inc     %r9
    jmp     .L1k

.L1n:
    inc     %r10
    jmp     .L1i
.L1d:

# ===========================================================================
# F (nj x nl)  =  C (nj x nm) * D (nm x nl)
#   rows      = nj    -> rbx
#   inner     = nm    -> r14
#   out cols  = nl    -> r13
#   MUL = C   (row stride nm)   base 40(%rbp)
#   ACC = D   (row stride nl)   base 48(%rbp)
#   OUT = F   (row stride nl)   base 32(%rbp)
# ===========================================================================
    xor     %r10d, %r10d                    # i = 0
.L2i:
    cmp     %rbx, %r10
    jge     .L2d

    # r8 = F + i*nl
    mov     %r10, %rax
    imul    %r13, %rax
    shl     $3, %rax
    mov     32(%rbp), %r8
    add     %rax, %r8                       # r8 = F row i base

    # rdi = C + i*nm
    mov     %r10, %rax
    imul    %r14, %rax
    shl     $3, %rax
    mov     40(%rbp), %rdi
    add     %rax, %rdi                      # rdi = C row i base

    # zero F row i (nl doubles)
    vpxor   %xmm0, %xmm0, %xmm0
    mov     %r13, %rcx
    mov     %r8, %rsi
.L2z:
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi
    dec     %rcx
    jnz     .L2z

    xor     %r9d, %r9d                      # k = 0
.L2k:
    cmp     %r14, %r9
    jge     .L2n

    vbroadcastsd (%rdi), %ymm1              # C[i][k]

    # rdx = D + k*nl
    mov     %r9, %rax
    imul    %r13, %rax
    shl     $3, %rax
    mov     48(%rbp), %rdx
    add     %rax, %rdx                      # rdx = D row k base

    mov     %r8, %rsi                       # rsi = F row i base

    # vector loop: floor(nl/4) blocks of 4 doubles
    mov     %r13, %rcx
    shr     $2, %rcx
    jz      .L2r
.L2v:
    vmovups (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  (%rsi), %ymm2, %ymm2
    vmovups %ymm2, (%rsi)
    add     $32, %rdx
    add     $32, %rsi
    dec     %rcx
    jnz     .L2v

    # scalar remainder: nl & 3 doubles
.L2r:
    mov     %r13, %rcx
    and     $3, %rcx
    jz      .L2c
.L2s:
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm2
    vaddsd  (%rsi), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)
    add     $8, %rdx
    add     $8, %rsi
    dec     %rcx
    jnz     .L2s

.L2c:
    add     $8, %rdi                        # advance to C[i][k+1]
    inc     %r9
    jmp     .L2k

.L2n:
    inc     %r10
    jmp     .L2i
.L2d:

# ===========================================================================
# G (ni x nl)  =  E (ni x nj) * F (nj x nl)
#   rows      = ni    -> r15
#   inner     = nj    -> rbx
#   out cols  = nl    -> r13
#   MUL = E   (row stride nj)   base (%rsp)
#   ACC = F   (row stride nl)   base 32(%rbp)
#   OUT = G   (row stride nl)   base 56(%rbp)
# ===========================================================================
    xor     %r10d, %r10d                    # i = 0
.L3i:
    cmp     %r15, %r10
    jge     .L3d

    # r8 = G + i*nl
    mov     %r10, %rax
    imul    %r13, %rax
    shl     $3, %rax
    mov     56(%rbp), %r8
    add     %rax, %r8                       # r8 = G row i base

    # rdi = E + i*nj
    mov     %r10, %rax
    imul    %rbx, %rax
    shl     $3, %rax
    mov     (%rsp), %rdi
    add     %rax, %rdi                      # rdi = E row i base

    # zero G row i (nl doubles)
    vpxor   %xmm0, %xmm0, %xmm0
    mov     %r13, %rcx
    mov     %r8, %rsi
.L3z:
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi
    dec     %rcx
    jnz     .L3z

    xor     %r9d, %r9d                      # k = 0
.L3k:
    cmp     %rbx, %r9
    jge     .L3n

    vbroadcastsd (%rdi), %ymm1              # E[i][k]

    # rdx = F + k*nl
    mov     %r9, %rax
    imul    %r13, %rax
    shl     $3, %rax
    mov     32(%rbp), %rdx
    add     %rax, %rdx                      # rdx = F row k base

    mov     %r8, %rsi                       # rsi = G row i base

    # vector loop: floor(nl/4) blocks of 4 doubles
    mov     %r13, %rcx
    shr     $2, %rcx
    jz      .L3r
.L3v:
    vmovups (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  (%rsi), %ymm2, %ymm2
    vmovups %ymm2, (%rsi)
    add     $32, %rdx
    add     $32, %rsi
    dec     %rcx
    jnz     .L3v

    # scalar remainder: nl & 3 doubles
.L3r:
    mov     %r13, %rcx
    and     $3, %rcx
    jz      .L3c
.L3s:
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm2
    vaddsd  (%rsi), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)
    add     $8, %rdx
    add     $8, %rsi
    dec     %rcx
    jnz     .L3s

.L3c:
    add     $8, %rdi                        # advance to E[i][k+1]
    inc     %r9
    jmp     .L3k

.L3n:
    inc     %r10
    jmp     .L3i
.L3d:

    vzeroupper
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mm3, .-mm3
