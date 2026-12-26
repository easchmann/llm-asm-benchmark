# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Unit-lower-triangular solve with scaling, done in place on B.
#   for i = 0 .. m-1:
#     B[i][j] = alpha * (B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j])
#
# Rows are processed in increasing i; the sum only reads rows k > i,
# which are still unmodified, so the in-place update is safe.
#
# GNU assembler, AT&T syntax, x86-64 System V, AVX (no AVX-512).
# Leaf function: no calls.

    .text
    .globl trmm
    .p2align 4

trmm:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15                 # rsp now 16-aligned
    sub     rsp, 16
    vmovsd  [rsp], xmm0         # spill alpha
    vbroadcastsd ymm15, [rsp]   # ymm15 = alpha in all lanes (AVX memory form)

    # Save args
    mov     rbx, rdi            # rbx = m
    mov     r12, rsi            # r12 = n
    mov     r13, rdx            # r13 = A
    mov     r14, rcx            # r14 = B

    # Row strides in bytes
    mov     rdi, rbx
    shl     rdi, 3              # rdi = 8*m (A row stride)
    mov     r15, r12
    shl     r15, 3              # r15 = 8*n (B row stride)

    # Per-i state
    xor     eax, eax            # rax = i = 0
    mov     r8, r14             # r8 = prow = B row i base
    lea     r9, [r13 + rdi]     # r9 = aptr0 = A[1][0]
    lea     r11, [r14 + r15]    # r11 = pBk0 = B row (i+1) base

.Li_top:
    lea     rdx, [rbx - 1]
    cmp     rax, rdx
    jge     .Lscale             # i >= m-1 -> only final row remains

    # ---- row i: nk = m - 1 - i k-iterations, nk >= 1 ----
    xor     ecx, ecx            # rcx = column byte offset within row

.Lblk_top:
    lea     rdx, [rcx + 32]
    cmp     rdx, r15            # full 4-double block available?
    jg      .Ltail              # signed compare: also skips when r15 < 32

    # accumulator = B[i][j..j+3]
    vmovupd ymm1, [r8 + rcx]
    mov     rsi, r9             # aptr = A[(i+1)][i]
    mov     r10, r11            # pBk  = B row (i+1)
    mov     rdx, rbx
    sub     rdx, rax
    sub     rdx, 1              # rdx = nk = m - 1 - i

.Lk_top:
    vbroadcastsd ymm2, [rsi]        # a = A[k][i]
    vmovupd ymm3, [r10 + rcx]       # B[k][j..j+3]
    vmulpd  ymm2, ymm2, ymm3
    vaddpd  ymm1, ymm1, ymm2        # acc += a * B[k]
    add     rsi, rdi                # next A row
    add     r10, r15                # next B row
    sub     rdx, 1
    jne     .Lk_top

    vmulpd  ymm1, ymm1, ymm15       # apply alpha
    vmovupd [r8 + rcx], ymm1
    add     rcx, 32
    jmp     .Lblk_top

.Ltail:
    # scalar remainder columns (n mod 4), or all columns when n < 4
    cmp     rcx, r15
    jae     .Lnext_i
    vmovsd  xmm1, [r8 + rcx]
    mov     rsi, r9
    mov     r10, r11
    mov     rdx, rbx
    sub     rdx, rax
    sub     rdx, 1

.Lk_tail_top:
    vmovsd  xmm2, [rsi]
    vmulsd  xmm2, xmm2, [r10 + rcx]
    vaddsd  xmm1, xmm1, xmm2
    add     rsi, rdi
    add     r10, r15
    sub     rdx, 1
    jne     .Lk_tail_top

    vmulsd  xmm1, xmm1, xmm15       # xmm15 lane 0 = alpha
    vmovsd  [r8 + rcx], xmm1
    add     rcx, 8
    jmp     .Ltail

.Lnext_i:
    add     r8, r15                 # prow = B row (i+1)
    add     r9, rdi
    add     r9, 8                   # aptr0 = A[(i+1)][i]
    lea     r11, [r8 + r15]         # pBk0 = B row (i+1) of new i
    inc     rax
    jmp     .Li_top

# ---- Phase D: scale row m-1 of B by alpha (empty sum) ----
# r8 already points at row m-1 (or row 0 when m == 1, since the i loop
# was skipped entirely).
.Lscale:
    xor     ecx, ecx
.Lsblk:
    lea     rdx, [rcx + 32]
    cmp     rdx, r15
    jg      .Lstail
    vmovupd ymm1, [r8 + rcx]
    vmulpd  ymm1, ymm1, ymm15
    vmovupd [r8 + rcx], ymm1
    add     rcx, 32
    jmp     .Lsblk
.Lstail:
    cmp     rcx, r15
    jae     .Ldone
    vmovsd  xmm1, [r8 + rcx]
    vmulsd  xmm1, xmm1, xmm15
    vmovsd  [r8 + rcx], xmm1
    add     rcx, 8
    jmp     .Lstail

.Ldone:
    add     rsp, 16
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret
