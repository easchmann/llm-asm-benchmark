# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# B[i][j] <- alpha * (B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j])
#
# GNU assembler, AT&T syntax, System V x86-64.

.text
.globl trmm
.type trmm, @function

# Register usage:
#   rdi = m                        rsi = n (scalar loop bound)
#   xmm0/ymm0 = alpha broadcast    r8  = &B[i][0]      (row i of B)
#   r9  = i (row index)            r10 = &B[k][0]      (row k of B)
#   r11 = k                        r12 = n & -4        (vector column count)
#   rbx = j (column index)         r13 = 8*m           (A row stride in bytes)
#   r14 = &A[k][i]                 r15 = 8*n           (B row stride in bytes)
#   ymm2 = broadcast A[k][i] (low lane usable as scalar)
#   ymm3, ymm4 = temporaries

trmm:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    vbroadcastss    ymm0, xmm0          # alpha in all lanes (low lane = alpha)
    mov             r12, rsi
    and             r12, -4             # j < r12 handled vectorized
    lea             r13, [rdi*8]        # 8*m
    lea             r15, [rsi*8]        # 8*n
    mov             r8, rcx             # B + 0 (row i = 0)
    xor             r9d, r9d            # i = 0

.Liloop:
    # r14 = &A[i+1][i] = A + 8*(i*m + i) + 8*m
    mov             rax, r9
    imul            rax, r13            # 8*m*i
    lea             r14, [rax + r9*8]   # + 8*i
    add             r14, r13            # + 8*m -> one row below diagonal
    lea             r10, [r8 + r15]     # r10 = &B[i+1][0]
    lea             r11, [r9 + 1]       # k = i + 1

.Lkloop:
    cmp             r11, rdi
    jge             .Lkdone
    vbroadcastsd    ymm2, qword ptr [r14]   # A[k][i] in all lanes

    xor             ebx, ebx            # j = 0
.Lvloop:
    cmp             rbx, r12
    jge             .Lvtail
    vmovupd         ymm3, [r8 + rbx*8]          # B[i][j..j+3]
    vmulpd          ymm4, ymm2, [r10 + rbx*8]   # A[k][i] * B[k][j..j+3]
    vaddpd          ymm3, ymm3, ymm4
    vmovupd         [r8 + rbx*8], ymm3
    add             rbx, 4
    jmp             .Lvloop

.Lvtail:
    mov             rax, r12            # scalar tail: j = n & -4 .. n-1
.Lsloop:
    cmp             rax, rsi
    jge             .Lsdone
    movsd           xmm3, [r10 + rax*8]
    mulsd           xmm3, xmm2          # xmm2 low lane = A[k][i]
    addsd           xmm3, [r8 + rax*8]
    movsd           [r8 + rax*8], xmm3
    inc             rax
    jmp             .Lsloop
.Lsdone:
    add             r14, r13            # &A[k][i] -> &A[k+1][i]
    add             r10, r15            # &B[k][0] -> &B[k+1][0]
    inc             r11
    jmp             .Lkloop

.Lkdone:
    # scale accumulated row i by alpha
    xor             ebx, ebx
.Lsvloop:
    cmp             rbx, r12
    jge             .Lsvtail
    vmulpd          ymm3, ymm0, [r8 + rbx*8]
    vmovupd         [r8 + rbx*8], ymm3
    add             rbx, 4
    jmp             .Lsvloop

.Lsvtail:
    mov             rax, r12
.Lssloop:
    cmp             rax, rsi
    jge             .Lssdone
    movsd           xmm3, [r8 + rax*8]
    mulsd           xmm3, xmm0
    movsd           [r8 + rax*8], xmm3
    inc             rax
    jmp             .Lssloop
.Lssdone:
    add             r8, r15             # next output row
    inc             r9
    cmp             r9, rdi
    jb              .Liloop

    vzeroupper
    pop             r15
    pop             r14
    pop             r13
    pop             r12
    pop             rbx
    ret

.size trmm, .-trmm
