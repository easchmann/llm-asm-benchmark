# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# x1 += A*y_1 ;  x2 += A^T*y_2
# GNU assembler, AT&T syntax, x86-64 SysV. Uses AVX (VEX 128-bit) and SSE2 scalar ops.

    .text
    .globl mvt
mvt:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A
    movq  %rsi, %r12          # r12 = x1
    movq  %rdx, %r13          # r13 = x2
    movq  %rcx, %r14          # r14 = y_1
    movq  %r8,  %r15          # r15 = y_2
    movq  %r9,  %rbx          # rbx = A base
                              # rdi = n, r10 = i, r11 = row pointer = A + i*n

# ---------------- x1[i] += dot(row_i(A), y_1) ----------------
    xorl  %r10d, %r10d        # i = 0
    movq  %rbx, %r11          # row pointer = A

.Lrow1:
    vxorpd %xmm0, %xmm0, %xmm0    # vector accumulator (4 doubles)
    vxorpd %xmm1, %xmm1, %xmm1    # scalar accumulator (tail)
    leaq  -4(%rdi), %rax          # vector loop limit: j <= n-4
    xorl  %ecx, %ecx              # j = 0

.Lvec1:
    cmpq  %rax, %rcx
    jg    .Ltail1
    vmovupd (%r11,%rcx,8), %xmm2  # A[i][j..j+3]
    vmovupd (%r14,%rcx,8), %xmm3  # y1[j..j+3]
    vmulpd %xmm3, %xmm2, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    addq  $4, %rcx
    jmp   .Lvec1

.Ltail1:
    cmpq  %rdi, %rcx
    jge   .Lrow1done
    vmovsd (%r11,%rcx,8), %xmm2   # A[i][j]
    vmovsd (%r14,%rcx,8), %xmm3   # y1[j]
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq  %rcx
    jmp   .Ltail1

.Lrow1done:
    # horizontal sum: xmm0 = [a, b] (lanes 0/1), xmm1 = scalar tail t
    # fold tail into lane 0, then spread it into both lanes so that the
    # horizontal pair-add covers a+t and b exactly once.  (Previous version
    # lost lanes / double-counted: it computed only x0+x1, then added that
    # sum to itself.)
    vaddsd %xmm1, %xmm0, %xmm0    # xmm0 = [a + t, b]
    vunpcklpd %xmm0, %xmm0, %xmm0 # xmm0 = [a + t, a + t]
    vhaddpd %xmm0, %xmm0, %xmm0   # both lanes = (a+t) + b = full dot product
    vaddsd (%r12,%r10,8), %xmm0, %xmm0   # += x1[i]
    vmovsd %xmm0, (%r12,%r10,8)          # store x1[i]

    movq  %rdi, %rax
    shlq  $3, %rax
    addq  %rax, %r11              # next row
    incq  %r10
    cmpq  %rdi, %r10
    jl    .Lrow1

# ---------------- x2[j] += A[i][j] * y_2[i]  (A^T y_2) ----------------
    xorl  %r10d, %r10d            # i = 0
    movq  %rbx, %r11              # row pointer = A

.Lrow2:
    vmovsd (%r15,%r10,8), %xmm4   # y_2[i] in low lane
    vunpcklpd %xmm4, %xmm4, %xmm4 # broadcast across both lanes
    leaq  -2(%rdi), %rax          # vector loop limit: j <= n-2
    xorl  %ecx, %ecx              # j = 0

.Lvec2:
    cmpq  %rax, %rcx
    jg    .Ltail2
    vmovupd (%r11,%rcx,8), %xmm2  # A[i][j..j+1]
    vmulpd %xmm4, %xmm2, %xmm2    # scale by y_2[i]
    vmovupd (%r13,%rcx,8), %xmm3  # x2[j..j+1]
    vaddpd %xmm2, %xmm3, %xmm3
    vmovupd %xmm3, (%r13,%rcx,8)  # store back
    addq  $2, %rcx
    jmp   .Lvec2

.Ltail2:
    cmpq  %rdi, %rcx
    jge   .Lrow2done
    vmovsd (%r11,%rcx,8), %xmm2   # A[i][j]
    vmulsd %xmm4, %xmm2, %xmm2    # * y_2[i]
    vaddsd (%r13,%rcx,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r13,%rcx,8)
    incq  %rcx
    jmp   .Ltail2

.Lrow2done:
    movq  %rdi, %rax
    shlq  $3, %rax
    addq  %rax, %r11              # next row
    incq  %r10
    cmpq  %rdi, %r10
    jl    .Lrow2

    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret
