# cholesky(long n, double *A)
# In-place Cholesky factorization of an n x n row-major matrix.
# Returns 0 on success, or j+1 of the first column j where the pivot d <= 0.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX (256-bit) for the inner dot products with scalar tails;
# no AVX-512, no external calls.
#
# Register usage:
#   rdi = n (preserved), rsi = A (preserved)
#   r8  = j (column index), r9 = i (row index)
#   r10 = &A[j][0], rdx = &A[j][j] then &A[i][0]
#   rax = k, rcx = vectorized k limit
#   r11 = &A[i][j]
#   xmm0/xmm1 = temporaries, xmm3 = scalar accumulator, xmm2/xmm4/xmm5 temps
#   xmm7 = A[j][j] = sqrt(d) (divisor)

    .text
    .globl cholesky
    .type  cholesky, @function
    .p2align 4
cholesky:
    xor r8d, r8d                     # j = 0

.Louter:
    cmp r8, rdi
    jge .Ldone                       # j == n -> return 0

    mov rax, r8
    imul rax, rdi
    lea r10, [rsi + rax*8]           # r10 = &A[j][0]
    lea rdx, [r10 + r8*8]            # rdx = &A[j][j]

    # ---- d = A[j][j] - sum_{k=0}^{j-1} A[j][k]^2 ----
    vxorpd ymm0, ymm0, ymm0
    mov rcx, r8
    and rcx, -4                      # largest multiple of 4 <= j
    xor rax, rax
    cmp rax, rcx
    jae .Ldtail
.Ldvec:
    vmovupd ymm1, [r10 + rax*8]      # A[j][k .. k+3]
    vmulpd  ymm1, ymm1, ymm1         # squares
    vaddpd  ymm0, ymm0, ymm1
    add rax, 4
    cmp rax, rcx
    jb .Ldvec

.Ldtail:
    # horizontal reduce ymm0 -> xmm3 (lane 0)
    vextractf128 xmm3, ymm0, 1
    vaddpd xmm3, xmm3, xmm0
    vunpckhpd xmm2, xmm3, xmm3
    vaddsd xmm3, xmm3, xmm2
.Ldtail_loop:                        # scalar remainder: k = rax .. j-1
    cmp rax, r8
    jae .Ldtail_done
    vmovsd xmm1, [r10 + rax*8]
    vmulsd xmm1, xmm1, xmm1
    vaddsd xmm3, xmm3, xmm1
    inc rax
    jmp .Ldtail_loop
.Ldtail_done:
    vmovsd xmm0, [rdx]               # A[j][j]
    vsubsd xmm1, xmm0, xmm3          # d = A[j][j] - sum

    vxorpd xmm3, xmm3, xmm3
    vcomisd xmm1, xmm3
    jbe .Lfail                       # !(d > 0), also catches NaN -> j+1

    vsqrtsd xmm7, xmm1, xmm1
    vmovsd [rdx], xmm7               # A[j][j] = sqrt(d)

    # ---- for i = j+1 .. n-1: A[i][j] = (A[i][j] - sum_k A[i][k]*A[j][k]) / A[j][j] ----
    lea rdx, [r10 + rdi*8]           # rdx = &A[j+1][0]
    mov r9, r8
    inc r9                           # i = j+1
.Lcol:
    cmp r9, rdi
    jge .Lcol_done

    vxorpd ymm2, ymm2, ymm2
    mov rcx, r8
    and rcx, -4
    xor rax, rax
    cmp rax, rcx
    jae .Lstail
.Lsvec:
    vmovupd ymm3, [rdx + rax*8]      # A[i][k .. k+3]
    vmovupd ymm4, [r10 + rax*8]      # A[j][k .. k+3]
    vmulpd  ymm3, ymm3, ymm4
    vaddpd  ymm2, ymm2, ymm3
    add rax, 4
    cmp rax, rcx
    jb .Lsvec

.Lstail:
    # horizontal reduce ymm2 -> xmm3 (lane 0)
    vextractf128 xmm3, ymm2, 1
    vaddpd xmm3, xmm3, xmm2
    vunpckhpd xmm4, xmm3, xmm3
    vaddsd xmm3, xmm3, xmm4
.Lstail_loop:                        # scalar remainder: k = rax .. j-1
    cmp rax, r8
    jae .Lstail_done
    vmovsd xmm5, [rdx + rax*8]
    vmulsd xmm5, xmm5, [r10 + rax*8]
    vaddsd xmm3, xmm3, xmm5
    inc rax
    jmp .Lstail_loop
.Lstail_done:
    lea r11, [rdx + r8*8]            # r11 = &A[i][j]
    vmovsd xmm5, [r11]
    vsubsd xmm5, xmm5, xmm3
    vdivsd xmm5, xmm5, xmm7
    vmovsd [r11], xmm5               # A[i][j] = (...)/A[j][j]

    lea rdx, [rdx + rdi*8]           # rdx = &A[i+1][0]
    inc r9
    jmp .Lcol

.Lcol_done:
    inc r8                           # j++
    jmp .Louter

.Lfail:
    lea rax, [r8 + 1]                # return j + 1
    vzeroupper
    ret

.Ldone:
    xor eax, eax                     # return 0
    vzeroupper
    ret

.Lend:
    .size cholesky, .Lend - cholesky
