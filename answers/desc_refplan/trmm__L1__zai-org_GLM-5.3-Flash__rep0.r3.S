# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# B[i][j] <- alpha * (B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j])
#
# GNU assembler, AT&T syntax, System V x86-64.

.text
.globl trmm
.type trmm, @function

# Register usage:
#   rdi = m                    rsi = n (scalar loop bound)
#   rdx = A (base pointer)     rcx = B (base pointer)
#   r9  = i (row index)        r8  = &B[i][0]      (row i of B)
#   r11 = k                    r10 = &B[k][0]      (row k of B)
#   rbx = j (column index)     r12 = n & -4        (vector column count)
#   r13 = 8*m (A row stride)   r14 = &A[k][i]      (absolute pointer)
#   r15 = 8*n (B row stride)   rax = scratch
#   ymm0 = alpha broadcast (low lane = alpha)
#   ymm2 = broadcast A[k][i] (low lane usable as scalar)
#   ymm3, ymm4 = temporaries

trmm:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    vbroadcastsd    %xmm0, %ymm0        # alpha in all lanes
    mov             %rsi, %r12
    and             $-4, %r12           # j < r12 handled vectorized
    lea             (%rdi,%rdi,8), %r13 # 8*m
    lea             (%rsi,%rsi,8), %r15 # 8*n
    mov             %rcx, %r8           # B + 0 (row i = 0)
    xor             %r9d, %r9d          # i = 0

.Liloop:
    # r14 = &A[i+1][i] = A + 8*(i*m + i) + 8*m
    # (offset computed in rax, then the actual base pointer rdx is added)
    mov             %r9, %rax
    imul            %r13, %rax          # 8*m*i
    lea             (%rax,%r9,8), %r14  # + 8*i
    add             %r13, %r14          # + 8*m -> one row below the diagonal
    add             %rdx, %r14          # + A base
    lea             (%r8,%r15), %r10    # r10 = &B[i+1][0]
    lea             1(%r9), %r11        # k = i + 1

.Lkloop:
    cmp             %rdi, %r11
    jge             .Lkdone
    vbroadcastsd    (%r14), %ymm2       # A[k][i] in all lanes

    xor             %ebx, %ebx          # j = 0
.Lvloop:
    cmp             %r12, %rbx
    jge             .Lvtail
    vmovupd         (%r8,%rbx,8), %ymm3         # B[i][j..j+3]
    vmulpd          (%r10,%rbx,8), %ymm2, %ymm4 # A[k][i] * B[k][j..j+3]
    vaddpd          %ymm4, %ymm3, %ymm3
    vmovupd         %ymm3, (%r8,%rbx,8)
    add             $4, %rbx
    jmp             .Lvloop

.Lvtail:
    mov             %r12, %rax          # scalar tail: j = n & -4 .. n-1
.Lsloop:
    cmp             %rsi, %rax
    jge             .Lsdone
    movsd           (%r10,%rax,8), %xmm3
    vmulsd          %xmm2, %xmm3, %xmm3 # xmm2 low lane = A[k][i]
    vaddsd          (%r8,%rax,8), %xmm3, %xmm3
    movsd           %xmm3, (%r8,%rax,8)
    inc             %rax
    jmp             .Lsloop
.Lsdone:
    add             %r13, %r14          # &A[k][i] -> &A[k+1][i]
    add             %r15, %r10          # &B[k][0] -> &B[k+1][0]
    inc             %r11
    jmp             .Lkloop

.Lkdone:
    # scale accumulated row i by alpha
    xor             %ebx, %ebx
.Lsvloop:
    cmp             %r12, %rbx
    jge             .Lsvtail
    vmulpd          (%r8,%rbx,8), %ymm0, %ymm3
    vmovupd         %ymm3, (%r8,%rbx,8)
    add             $4, %rbx
    jmp             .Lsvloop

.Lsvtail:
    mov             %r12, %rax
.Lssloop:
    cmp             %rsi, %rax
    jge             .Lssdone
    vmulsd          (%r8,%rax,8), %xmm0, %xmm3
    movsd           %xmm3, (%r8,%rax,8)
    inc             %rax
    jmp             .Lssloop
.Lssdone:
    add             %r15, %r8           # next output row
    inc             %r9
    cmp             %rdi, %r9
    jb              .Liloop

    vzeroupper
    pop             %r15
    pop             %r14
    pop             %r13
    pop             %r12
    pop             %rbx
    ret

.size trmm, .-trmm
