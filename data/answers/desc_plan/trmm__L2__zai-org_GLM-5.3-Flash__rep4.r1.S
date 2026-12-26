# trmm: B = alpha * A^T * B  (in-place on B)
# A: m x m unit lower triangular (element (k,i), k > i, is used)
# B: m x n, row-major, overwritten with the result
#
# Algorithm (allows in-place update):
#   Phase 1: for each row i of B: B(i,:) *= alpha
#   Phase 2: for i = 0 .. m-2:
#              for k = i+1 .. m-1:
#                B(i,:) += A(k,i) * B(k,:)
#   When phase 2 step i runs, rows k > i hold alpha*B_orig(k,:)
#   (rows < i are final but never read again; rows k are only read),
#   so raw A values are used directly without further scaling.
#
# GNU assembler, AT&T syntax, x86-64 System V. SSE2/AVX/AVX2 only.

    .text
    .globl trmm
    .p2align 4
trmm:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              # rbx = m
    mov     %rsi, %r15
    shl     $3, %r15                # r15 = 8*n  (row stride of B in bytes)
    mov     %rbx, %rbp
    shl     $3, %rbp                # rbp = 8*m  (row stride of A in bytes)
    mov     %rdx, %r13              # r13 = A
    mov     %rcx, %r14              # r14 = B
    vbroadcastsd %xmm0, %ymm15      # ymm15 = alpha broadcast (4 lanes)
    vmovapd %xmm0, %xmm2            # xmm2 = scalar alpha (for phase 1 tail)

# ---------------- Phase 1: scale every row of B by alpha ----------------
    mov     %r14, %rdi              # running destination row pointer
    xor     %r12, %r12              # i = 0
.Lscale_i:
    mov     %rsi, %rax
    shr     $2, %rax                # number of 4-element vector blocks
    mov     %rdi, %rdx              # vector pointer for this row
    test    %rax, %rax
    jz      .Lscale_tail_setup
.Lscale_vec:
    vmovupd (%rdx), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    add     $32, %rdx
    dec     %rax
    jnz     .Lscale_vec
.Lscale_tail_setup:
    mov     %rsi, %rcx
    and     $3, %rcx                # n mod 4
    jz      .Lscale_next
    mov     %r15, %rax
    and     $-32, %rax              # (n & ~3) * 8 bytes
    lea     (%rdi, %rax), %rdx      # scalar tail start
.Lscale_tail:
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx)
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscale_tail
.Lscale_next:
    add     %r15, %rdi
    inc     %r12
    cmp     %rbx, %r12
    jb      .Lscale_i

# ---------------- Phase 2: B(i,:) += A(k,i) * B(k,:) ----------------
    mov     %rbx, %r8
    dec     %r8                     # r8 = m - 1
    jz      .Ldone                  # m == 1: nothing to do

    mov     %r14, %rdi              # rdi = fixed destination row i
    xor     %r12, %r12              # i = 0
.Li_loop:
    # r10 = running source row pointer (starts at row i+1)
    lea     (%rdi, %r15), %r10
    # r11 = A pointer of element (k=i+1, i):
    #   A + ((i+1)*m + i)*8 = A + i*8m + 8m + 8i
    mov     %r12, %rax
    imul    %rbp, %rax              # 8*m*i
    mov     %r12, %r11
    shl     $3, %r11                # 8*i            (FIXED: was 9*i)
    add     %rax, %r11              # 8*m*i + 8*i
    add     %rbp, %r11              # + 8*m
    add     %r13, %r11              # + A
    # rdx = k loop trip count = m - 1 - i
    mov     %r8, %rdx
    sub     %r12, %rdx
.Lk_loop:
    vmovsd  (%r11), %xmm5           # scalar A(k,i)
    vbroadcastsd %xmm5, %ymm4       # ymm4 = A(k,i) broadcast
    # vector loop over j, 4 doubles per iteration
    mov     %rsi, %rax
    shr     $2, %rax
    xor     %r9, %r9
    test    %rax, %rax
    jz      .Lk_tail_setup
.Lk_vec:
    vmovupd (%rdi, %r9), %ymm0
    vmovupd (%r10, %r9), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi, %r9)
    add     $32, %r9
    dec     %rax
    jnz     .Lk_vec
.Lk_tail_setup:
    mov     %rsi, %rcx
    and     $3, %rcx                # n mod 4
    jz      .Lk_end
    mov     %r15, %rax
    and     $-32, %rax              # (n & ~3) * 8 bytes
    lea     (%r10, %rax), %r9       # source tail pointer
    lea     (%rdi, %rax), %rax      # destination tail pointer
.Lk_tail:
    vmovsd  (%rax), %xmm0
    vmovsd  (%r9), %xmm1
    vmulsd  %xmm5, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    add     $8, %rax
    add     $8, %r9
    dec     %rcx
    jnz     .Lk_tail
.Lk_end:
    add     %r15, %r10              # next source row (k++)
    add     %rbp, %r11              # next element of column i of A
    dec     %rdx
    jnz     .Lk_loop
.Li_next:
    add     %r15, %rdi              # next destination row
    inc     %r12
    cmp     %r8, %r12               # while i < m-1
    jb      .Li_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
