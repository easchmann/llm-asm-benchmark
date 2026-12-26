# -----------------------------------------------------------------------------
# mm3.S - x86-64 GNU assembler, AT&T syntax, System V ABI
#
# Computes:
#   E = A(ni x nk) * B(nk x nj)
#   F = C(nj x nm) * D(nm x nl)
#   G = E(ni x nj) * F(nj x nl)
#
# All matrices row-major. Uses AVX (256-bit) for the k-axis dot products,
# falling back to scalar SSE/VEX for the tail columns (n % 4).
# -----------------------------------------------------------------------------

    .text
    .globl mm3
    .type mm3, @function
    .p2align 4

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
# stack: [rsp0+8]=A [rsp0+16]=B [rsp0+24]=F [rsp0+32]=C [rsp0+40]=D [rsp0+48]=G
mm3:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %r9                       # stash E pointer on the stack (7 pushes)

    mov %rsi, %rbx                 # rbx = nj
    mov %rcx, %rbp                 # rbp = nl
    mov %r8,  %r12                 # r12 = nm
    mov 88(%rsp), %r13             # r13 = C   (rsp0+32, shifted by 56)
    mov 96(%rsp), %r14             # r14 = D   (rsp0+40)
    mov %rdi, %r15                 # r15 = ni

    # ---------------- call 1: E = A(ni x nk) * B(nk x nj) ----------------
    mov %rbx, %rsi                 # n = nj
    mov 64(%rsp), %rcx             # A = A   (rsp0+8)
    mov 72(%rsp), %r8              # B = B   (rsp0+16)
    # rdi=ni, rdx=nk, r9=E already in place
    call mm3k

    # ---------------- call 2: F = C(nj x nm) * D(nm x nl) ----------------
    mov %rbx, %rdi                 # m = nj
    mov %rbp, %rsi                 # n = nl
    mov %r12, %rdx                 # k = nm
    mov %r13, %rcx                 # A = C
    mov %r14, %r8                  # B = D
    mov 80(%rsp), %r9              # out = F (rsp0+24)
    call mm3k

    # ---------------- call 3: G = E(ni x nj) * F(nj x nl) ----------------
    mov %r15, %rdi                 # m = ni
    mov %rbp, %rsi                 # n = nl
    mov %rbx, %rdx                 # k = nj
    mov (%rsp), %rcx               # A = E (saved at [rsp])
    mov 80(%rsp), %r8              # B = F
    mov 104(%rsp), %r9             # out = G (rsp0+48)
    call mm3k

    vzeroupper
    pop %r9
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size mm3, .-mm3

# -----------------------------------------------------------------------------
# Internal kernel:  OUT(m x n) = A(m x k) * B(k x n)
#   rdi = m      rsi = n (ld of B and OUT)   rdx = k (ld of A)
#   rcx = A      r8  = B                     r9  = OUT
#
# For each row i of A / OUT, and for each group of 4 columns j of B / OUT,
# accumulate over k: out[j..j+3] += A[i,k] * B[k, j..j+3].
# Registers within kernel:
#   rbx = i, rbp = n, r12 = A base, r13 = B base, r14 = C base,
#   r15 = k, rdi = row of C, r11 = row base of A,
#   r9 = n*8 (row stride of B in bytes), r8 = column index,
#   rsi = byte column offset, rdx = current A element, rax = address in B,
#   rcx = k counter, r10 = scratch, ymm0/ymm1/ymm3 = working vectors
# -----------------------------------------------------------------------------
    .type mm3k, @function
    .p2align 4
mm3k:
    push %rdi                      # save m (also keeps stack slot for it)
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rsi, %rbp                 # rbp = n
    mov %rcx, %r12                 # r12 = A
    mov %r8,  %r13                 # r13 = B
    mov %r9,  %r14                 # r14 = OUT
    mov %rdx, %r15                 # r15 = k
    xor %ebx, %ebx                 # i = 0

.Lrow:
    cmp 48(%rsp), %rbx             # i < m ?  (m = 7th slot from top)
    jae .Ldone

    # rdi = OUT row pointer = OUT + i*n*8
    mov %rbx, %rdi
    imul %rbp, %rdi
    shl $3, %rdi
    add %r14, %rdi

    # r11 = A row base = A + i*k*8
    mov %r15, %rax
    shl $3, %rax
    imul %rbx, %rax
    add %r12, %rax
    mov %rax, %r11

    # r9 = n*8 (byte row stride of B)
    mov %rbp, %r9
    shl $3, %r9

    xor %r8d, %r8d                 # column index j = 0

.Lchunk:
    lea 4(%r8), %r10
    cmp %rbp, %r10
    ja .Ltail                      # fewer than 4 columns left -> scalar tail

    mov %r8, %rsi
    shl $3, %rsi                   # rsi = j*8 byte offset

    vxorpd %ymm3, %ymm3, %ymm3     # accumulator = 0
    mov %r11, %rdx                 # rdx = &A[i,0]
    mov %rsi, %rax                 # rax = byte address of B[k0, j] (k0 = 0)
    mov %r15, %rcx                 # rcx = k counter

.Lkv:
    vbroadcastsd (%rdx), %ymm0     # broadcast A[i,k]
    vmulpd (%r13,%rax), %ymm0, %ymm1
    vaddpd %ymm1, %ymm3, %ymm3
    add $8, %rdx                   # next A element
    add %r9, %rax                  # next row of B (same columns j..j+3)
    dec %rcx
    jnz .Lkv

    vmovupd %ymm3, (%rdi,%rsi)     # store 4 results
    add $4, %r8
    jmp .Lchunk

.Ltail:
    cmp %rbp, %r8
    jae .Lrowend                   # all columns of this row done

    vxorpd %xmm0, %xmm0, %xmm0     # scalar accumulator = 0
    mov %r11, %rdx                 # rdx = &A[i,0]
    mov %r8, %rsi
    shl $3, %rsi                   # rsi = j*8
    mov %rsi, %rax                 # rax = &B[0,j]
    mov %r15, %rcx                 # rcx = k counter

.Lkt:
    vmovsd (%rdx), %xmm1           # A[i,k]
    vmulsd (%r13,%rax), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %rdx
    add %r9, %rax
    dec %rcx
    jnz .Lkt

    vmovsd %xmm0, (%rdi,%rsi)
    inc %r8
    jmp .Ltail

.Lrowend:
    inc %rbx
    jmp .Lrow

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    pop %rdi
    ret
    .size mm3k, .-mm3k

    .section .note.GNU-stack,"",@progbits
