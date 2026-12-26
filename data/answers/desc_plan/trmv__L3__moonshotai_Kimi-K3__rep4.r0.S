    .text
    .globl  trmv
    .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y
#
# Working registers:
#   rax  = row index i
#   r8   = pointer to start of current L row (L + 8*i*n), advanced by r10
#   r9   = running pointer into current L row
#   r10  = row stride in bytes (8*n)
#   r11  = remaining element count in current row (starts at i+1)
#   rbx  = running pointer into x (saved/restored: callee-saved)
#   ymm0 = vector accumulator (4 partial sums)
#   xmm0 = scalar total after per-row horizontal reduction

trmv:
    pushq   %rbx                    # save callee-saved rbx

    movq    %rdi, %r10              # r10 = n
    shlq    $3, %r10                # r10 = 8*n (row stride in bytes)
    xorl    %eax, %eax              # i = 0
    movq    %rsi, %r8               # r8 = &L[0][0]

.Louter:
    cmpq    %rdi, %rax              # i == n ?
    je      .Ldone

    leaq    1(%rax), %r11           # row length m = i + 1
    movq    %r8, %r9                # r9 -> L[i][0]
    movq    %rdx, %rbx              # rbx -> x[0]
    vxorpd  %ymm0, %ymm0, %ymm0     # clear vector accumulator

# --- vector main loop: 4 doubles per iteration -------------------------
.Lvec:
    cmpq    $4, %r11
    jl      .Lreduce
    vmovupd (%r9), %ymm1            # 4 doubles of L row
    vmovupd (%rbx), %ymm2           # 4 doubles of x
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %r9
    addq    $32, %rbx
    subq    $4, %r11
    jmp     .Lvec

# --- horizontal reduction of ymm0 into low 64 bits of xmm0 -------------
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 2 lanes
    vaddpd  %xmm1, %xmm0, %xmm0     # 2 partial sums remain
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1[63:0] = xmm0[127:64]
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0[63:0] = total (0.0 if vec loop ran 0 times)

# --- scalar tail loop: 0..3 leftover elements --------------------------
.Ltail:
    testq   %r11, %r11
    je      .Lstore
    vmovsd  (%r9), %xmm1
    vmovsd  (%rbx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r9
    addq    $8, %rbx
    subq    $1, %r11
    jmp     .Ltail

# --- store y[i] and advance to next row --------------------------------
.Lstore:
    vmovsd  %xmm0, (%rcx,%rax,8)    # y[i] = total
    addq    %r10, %r8               # r8 -> start of next L row
    addq    $1, %rax                # i++
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %rbx
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
