    .text
    .globl cholesky
    .type cholesky, @function

# long cholesky(long n, double *A)
#   rdi = n, rsi = A
#
# Register plan (outer):
#   r8  = n
#   r9  = A base
#   r10 = j
#   r11 = &A[j*n]   (row j base)
#   rbx = &A[i*n]   (row i base)
#   rbp = i
#   r12 = n*8       (row stride in bytes)
#
# Dot kernel (inlined via macro-like code at .Ldot):
#   rcx = k count (number of doubles)
#   rdx = ptr to row i elements (x)
#   rax = ptr to row j elements (y)
#   returns sum in xmm0 (scalar double)

cholesky:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8               # n
    mov     %rsi, %r9               # A
    mov     %rdi, %r12
    shl     $3, %r12                # n*8 byte stride

    xor     %r10, %r10              # j = 0
    mov     %r9, %r11               # row j base = A

.Louter:
    cmp     %r8, %r10
    jge     .Lsuccess

    # ---- d = A[j*n+j] - sum_{k<j} A[j*n+k]^2 ----
    # dot(row_j, row_j, j)
    mov     %r10, %rcx              # count = j
    mov     %r11, %rdx              # x = &A[j*n]
    mov     %r11, %rax              # y = &A[j*n]
    call    .Ldot_local             # local call, returns xmm0 = sum

    # d = A[j][j] - sum
    mov     %r10, %rax
    shl     $3, %rax
    add     %r11, %rax              # &A[j*n+j]
    vmovsd  (%rax), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1     # d

    # if (!(d > 0.0)) return j+1
    vxorpd  %xmm2, %xmm2, %xmm2
    vcomisd %xmm2, %xmm1            # compare d with 0
    jbe     .Lfail                  # also catches NaN (PF set -> CF set -> jbe)

    vsqrtsd %xmm1, %xmm1, %xmm1     # d = sqrt(d)
    vmovsd  %xmm1, (%rax)           # A[j*n+j] = d

    # reciprocal not used (need exact division semantics): keep d in xmm15
    vmovsd  %xmm1, %xmm15

    # ---- inner loop over i = j+1 .. n-1 ----
    lea     1(%r10), %rbp           # i = j+1
    mov     %r11, %rbx
    add     %r12, %rbx              # &A[i*n] = row j base + stride

.Linner:
    cmp     %r8, %rbp
    jge     .Lnext_j

    # s = A[i*n+j] - dot(row_i, row_j, j)
    mov     %r10, %rcx              # count = j
    mov     %rbx, %rdx              # x = &A[i*n]
    mov     %r11, %rax              # y = &A[j*n]
    call    .Ldot_local             # xmm0 = sum

    mov     %r10, %rax
    shl     $3, %rax
    add     %rbx, %rax              # &A[i*n+j]
    vmovsd  (%rax), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1     # s
    vdivsd  %xmm15, %xmm1, %xmm1    # s / d
    vmovsd  %xmm1, (%rax)

    inc     %rbp
    add     %r12, %rbx
    jmp     .Linner

.Lnext_j:
    inc     %r10
    add     %r12, %r11
    jmp     .Louter

.Lsuccess:
    xor     %eax, %eax
    jmp     .Lret

.Lfail:
    lea     1(%r10), %rax

.Lret:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

# ---------------------------------------------------------------
# Local dot-product helper (reached only via `call` from above;
# it is part of this function's body, not an external call).
#
#   rcx = number of doubles (>= 0)
#   rdx = pointer x
#   rax = pointer y
# out:
#   xmm0 = sum_{t<rcx} x[t]*y[t]
# clobbers: rcx, rdx, rax, rsi, rdi, xmm0-xmm8
# ---------------------------------------------------------------
.Ldot_local:
    vxorpd  %xmm0, %xmm0, %xmm0
    test    %rcx, %rcx
    jle     .Ldot_done_scalar0

    vxorpd  %xmm4, %xmm4, %xmm4     # acc0 (ymm)
    vxorpd  %xmm5, %xmm5, %xmm5     # acc1
    vxorpd  %xmm6, %xmm6, %xmm6     # acc2
    vxorpd  %xmm7, %xmm7, %xmm7     # acc3

    mov     %rcx, %rsi              # remaining
    xor     %rdi, %rdi              # byte offset

    # --- 16 doubles per iteration ---
    cmp     $16, %rsi
    jl      .Ldot_tail8
.Ldot_loop16:
    vmovupd 0(%rdx,%rdi), %ymm1
    vmovupd 32(%rdx,%rdi), %ymm2
    vmovupd 64(%rdx,%rdi), %ymm3
    vmovupd 96(%rdx,%rdi), %ymm8

    vmulpd  0(%rax,%rdi), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    vmulpd  32(%rax,%rdi), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5
    vmulpd  64(%rax,%rdi), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm6, %ymm6
    vmulpd  96(%rax,%rdi), %ymm8, %ymm8
    vaddpd  %ymm8, %ymm7, %ymm7

    add     $128, %rdi
    sub     $16, %rsi
    cmp     $16, %rsi
    jge     .Ldot_loop16

.Ldot_tail8:
    cmp     $8, %rsi
    jl      .Ldot_tail4
    vmovupd 0(%rdx,%rdi), %ymm1
    vmovupd 32(%rdx,%rdi), %ymm2
    vmulpd  0(%rax,%rdi), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    vmulpd  32(%rax,%rdi), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5
    add     $64, %rdi
    sub     $8, %rsi

.Ldot_tail4:
    cmp     $4, %rsi
    jl      .Ldot_reduce
    vmovupd 0(%rdx,%rdi), %ymm1
    vmulpd  0(%rax,%rdi), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm6, %ymm6
    add     $32, %rdi
    sub     $4, %rsi

.Ldot_reduce:
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm1, %xmm4, %xmm4     # [a0+a2, a1+a3]
    vunpckhpd %xmm4, %xmm4, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm0     # scalar sum

    # --- scalar remainder (0..3 elements) ---
    test    %rsi, %rsi
    jle     .Ldot_done
.Ldot_scalar:
    vmovsd  0(%rdx,%rdi), %xmm1
    vmulsd  0(%rax,%rdi), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %rdi
    dec     %rsi
    jg      .Ldot_scalar

.Ldot_done:
    ret

.Ldot_done_scalar0:
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
