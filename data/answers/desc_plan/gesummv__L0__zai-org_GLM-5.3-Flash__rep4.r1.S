# gesummv: y = alpha*A*x + beta*B*x (with tmp = A*x as scratch)
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
# GNU assembler, AT&T syntax, x86-64 System V. AVX (no AVX-512, no FMA required).

    .text
    .globl gesummv
    .type  gesummv, @function
gesummv:
    # incoming: rdi = n, xmm0 = alpha, xmm1 = beta
    #           rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    push    %rbp
    push    %rbx

    mov     %rdi, %rbx              # rbx = n (kept for row stride / counts)
    mov     %rdi, %rbp              # rbp = outer-loop countdown (n rows)
    # rsi/rdi = A row base / A inner ptr, rdx = B row base,
    # r8 = x base, rcx = tmp ptr, r9 = y ptr  -- all already set by caller.

.Louter:                            # ---- per row i ----
    # zero accumulators: vector (ymm2/ymm3) and scalar tail (xmm4/xmm5)
    vxorps  %ymm2, %ymm2, %ymm2    # acc for tmp[i]
    vxorps  %ymm3, %ymm3, %ymm3    # acc for y[i]
    vxorps  %xmm4, %xmm4, %xmm4    # tail acc for tmp
    vxorps  %xmm5, %xmm5, %xmm5    # tail acc for y

    mov     %rsi, %rdi              # rdi = &A[i][0]
    mov     %rdx, %r10              # r10 = &B[i][0]
    mov     %r8,  %r11              # r11 = &x[0]

    # --- vector loop over j in steps of 4: k = n / 4 iterations ---
    mov     %rbx, %rax
    shr     $2, %rax                # rax = floor(n/4)
    test    %rax, %rax
    jz      .Ltail
.Lvec:
    vmovupd (%r11), %ymm6          # x[j..j+3]
    vmovupd (%rdi), %ymm7          # A[i][j..j+3]
    vmovupd (%r10), %ymm8          # B[i][j..j+3]
    vmulpd  %ymm7, %ymm6, %ymm9
    vaddpd  %ymm2, %ymm9, %ymm2    # accT += A*x
    vmulpd  %ymm8, %ymm6, %ymm9
    vaddpd  %ymm3, %ymm9, %ymm3    # accY += B*x
    add     $32, %rdi
    add     $32, %r10
    add     $32, %r11
    dec     %rax
    jnz     .Lvec

.Ltail:
    # --- scalar tail: t = n mod 4 elements, continues from pointer state ---
    mov     %rbx, %rax
    and     $3, %rax
    test    %rax, %rax
    jz      .Lreduce
.Lsc:
    vmovsd  (%r11), %xmm6          # x[j]
    vmovsd  (%rdi), %xmm7          # A[i][j]
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4    # tailT += A*x
    vmovsd  (%r10), %xmm7          # B[i][j]
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5    # tailY += B*x
    add     $8, %rdi
    add     $8, %r10
    add     $8, %r11
    dec     %rax
    jnz     .Lsc

.Lreduce:
    # --- horizontal reduction of vector accumulators ---
    # reduce accT (ymm2) to scalar xmm2
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    # reduce accY (ymm3) to scalar xmm3
    vextractf128 $1, %ymm3, %xmm6
    vaddpd  %xmm6, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3
    # fold in the tail sums
    vaddsd  %xmm4, %xmm2, %xmm2    # xmm2 = full tmp[i] sum
    vaddsd  %xmm5, %xmm3, %xmm3    # xmm3 = full (B*x)[i] sum

    # --- store tmp[i] and final combine y[i] = alpha*tmp[i] + beta*y[i] ---
    vmovsd  %xmm2, (%rcx)
    add     $8, %rcx
    vmulsd  %xmm3, %xmm1, %xmm6    # beta * (B*x)[i]
    vmulsd  %xmm2, %xmm0, %xmm7    # alpha * tmp[i]
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%r9)
    add     $8, %r9

    # --- advance A and B to the next row: stride = 8*n bytes ---
    mov     %rbx, %rax
    shl     $3, %rax               # rax = 8*n bytes per row
    add     %rax, %rsi
    add     %rax, %rdx
    dec     %rbp
    jnz     .Louter

    vzeroupper
    pop     %rbx
    pop     %rbp
    ret
.Lend:
    .size gesummv, .Lend-gesummv
