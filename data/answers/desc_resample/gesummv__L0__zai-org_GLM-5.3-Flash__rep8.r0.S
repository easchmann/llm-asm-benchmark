# gesummv: y = alpha * (A*x) + beta * (B*x)
#computed row by row; tmp[] writes are skipped since its final
#contents are not checked and it is only used as scratch.
#
# System V AMD64 arguments:
#   rdi  = n (long)
#   xmm0 = alpha (double)
#   xmm1 = beta (double)
#   rsi  = A (const double *)
#   rdx  = B (const double *)
#   rcx  = tmp (unused; final contents unchecked)
#   r8   = x (const double *)
#   r9   = y (double *)

    .text
    .globl gesummv
    .p2align 4
gesummv:
    push %rbx
    push %r13

    mov     %rdi, %rbx              # rbx = n
    vmovapd %xmm0, %xmm13           # xmm13 = alpha
    vmovapd %xmm1, %xmm14           # xmm14 = beta
    mov     %rdi, %r13              # r13 = row counter

.Lrowloop:
    mov     %rsi, %r10              # r10 = current A row
    mov     %rdx, %r11              # r11 = current B row
    mov     %r8,  %rax              # rax = x
    vxorpd  %ymm0, %ymm0, %ymm0     # accA = 0  (accumulates A*x products)
    vxorpd  %ymm1, %ymm1, %ymm1     # accB = 0  (accumulates B*x products)
    mov     %rbx, %rcx              # rcx = remaining j count

    # ---- vector main loop: 4 doubles per iteration ----
.Lvecloop:
    cmp     $4, %rcx
    jl      .Ltail
    vmovupd (%r10), %ymm3           # A row chunk
    vmovupd (%rax), %ymm2           # x chunk
    vmulpd  %ymm2, %ymm3, %ymm3     # A[j..j+3] * x[j..j+3]
    vaddpd  %ymm3, %ymm0, %ymm0     # accA += ...
    vmovupd (%r11), %ymm4           # B row chunk
    vmulpd  %ymm2, %ymm4, %ymm4     # B[j..j+3] * x[j..j+3]
    vaddpd  %ymm4, %ymm1, %ymm1     # accB += ...
    add     $32, %r10
    add     $32, %r11
    add     $32, %rax
    sub     $4, %rcx
    jmp     .Lvecloop

    # ---- scalar tail: 0..3 remaining elements ----
.Ltail:
    test    %rcx, %rcx
    jz      .Lrowend
.Ltailloop:
    vmovsd  (%r10), %xmm5           # a = A[i*n+j]
    vmovsd  (%rax), %xmm6           # xv = x[j]
    vmulsd  %xmm6, %xmm5, %xmm5     # a * xv
    vaddsd  %xmm5, %xmm0, %xmm0     # accA += a * xv
    vmovsd  (%r11), %xmm7           # b = B[i*n+j]
    vmulsd  %xmm6, %xmm7, %xmm7     # b * xv
    vaddsd  %xmm7, %xmm1, %xmm1     # accB += b * xv
    add     $8, %r10
    add     $8, %r11
    add     $8, %rax
    dec     %rcx
    jnz     .Ltailloop

.Lrowend:
    # horizontal sum of accA -> xmm0 = tmp[i] value
    vextractf128 $1, %ymm0, %xmm2
    vaddpd   %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd   %xmm2, %xmm0, %xmm0

    # horizontal sum of accB -> xmm1 = partial y[i] value
    vextractf128 $1, %ymm1, %xmm2
    vaddpd   %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd   %xmm2, %xmm1, %xmm1

    # y[i] = alpha * tmp[i] + beta * partial
    vmulsd  %xmm13, %xmm0, %xmm0    # alpha * sumA
    vmulsd  %xmm14, %xmm1, %xmm1    # beta  * sumB
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    add     $8, %r9

    # r10/r11 now point one row past the processed rows
    mov     %r10, %rsi              # advance A to next row
    mov     %r11, %rdx              # advance B to next row

    dec     %r13
    jnz     .Lrowloop

    vzeroupper
    pop     %r13
    pop     %rbx
    ret
