# void trmm(long m, long n, double alpha, const double *A, double *B)
# B[i][j] = alpha * ( B[i][j] + sum_{k>i} A[k][i] * B[k][j] )
# Rows processed with i ascending so rows k > i still hold original values
# when row i is computed and overwritten, matching the reference order.
#
# The bug fixed relative to the previous version: the 32-byte vector block
# loop entered its body and loaded/stored a full ymm *before* checking that
# the block fit inside the row. For small n (n < 4) that read past the end
# of B and corrupted neighbouring rows, crashing on the tests. Now the
# bounds check happens at the top of the loop, before touching memory.

    .text
    .globl trmm
    .type trmm, @function
trmm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # alpha broadcast to all lanes of ymm15 (low xmm lane used for tail too)
    vbroadcastsd %xmm0, %ymm15

    # r10 = n * 8  = row stride of B in bytes
    movq %rsi, %r10
    shlq $3, %r10

    # rbx = i, rdi = m, rsi = n, rcx = A, r8 = B (all kept intact)
    xorl %ebx, %ebx

.Louter:
    # r12 = B + i*n*8  (start of row i of B)
    movq %rbx, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    leaq (%r8,%rax), %r12
    # r11 = rowEnd = r12 + n*8
    leaq (%r12,%r10), %r11

    # r13 = byte offset in A of element (i+1)*m + i, i.e. &A[k=i+1][col=i]
    movq %rbx, %r13
    imulq %rdi, %r13
    addq %rdi, %r13
    addq %rbx, %r13
    shlq $3, %r13

    # r15 = kCount = m - (i+1)   (number of k > i terms)
    movq %rdi, %r15
    subq %rbx, %r15
    decq %r15

    #------------------ vector part: 4 doubles at a time ------------------
.Lvblock:
    # only process a block if it lies fully inside this row
    movq %r12, %rax
    addq $32, %rax
    cmpq %r11, %rax
    ja .Ltail

    leaq (%rcx,%r13), %r14        # &A[(i+1)*m + i]
    movq %r12, %rax
    addq %r10, %rax               # &B[(i+1)*n + j]
    vmovupd (%r12), %ymm0         # acc = B[i][j..j+3]
    movq %r15, %r9
    testq %r9, %r9
    jz .Lvscale
.Lkloop:
    vbroadcastsd (%r14), %ymm1    # A[k][i]
    vmovupd (%rax), %ymm2         # B[k][j..j+3]
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq %r10, %rax               # next B row (k+1)
    leaq (%r14,%rdi,8), %r14      # next A element: += m*8 bytes
    decq %r9
    jnz .Lkloop
.Lvscale:
    vmulpd %ymm15, %ymm0, %ymm0   # acc *= alpha
    vmovupd %ymm0, (%r12)
    addq $32, %r12
    jmp .Lvblock

    #------------------ scalar tail: remaining 0..3 columns ----------------
.Ltail:
    cmpq %r11, %r12
    jae .Lnext
    leaq (%rcx,%r13), %r14        # &A[(i+1)*m + i]
    movq %r12, %rax
    addq %r10, %rax               # &B[(i+1)*n + j]
    vmovsd (%r12), %xmm0          # acc = B[i][j]
    movq %r15, %r9
    testq %r9, %r9
    jz .Ltscale
.Ltkloop:
    vmovsd (%r14), %xmm1          # A[k][i]
    vmulsd (%rax), %xmm1, %xmm1   # * B[k][j]
    vaddsd %xmm1, %xmm0, %xmm0
    addq %r10, %rax
    leaq (%r14,%rdi,8), %r14
    decq %r9
    jnz .Ltkloop
.Ltscale:
    vmulsd %xmm15, %xmm0, %xmm0   # acc *= alpha
    vmovsd %xmm0, (%r12)
    addq $8, %r12
    jmp .Ltail

.Lnext:
    incq %rbx
    cmpq %rdi, %rbx
    jb .Louter

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size trmm, .-trmm
