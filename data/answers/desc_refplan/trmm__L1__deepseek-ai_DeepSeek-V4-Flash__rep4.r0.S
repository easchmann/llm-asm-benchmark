.globl trmm
.text
trmm:
    pushq %rbx
    pushq %r12
    vbroadcastsd %xmm0, %ymm0          # broadcast alpha to all lanes

    movq %rsi, %rbx                    # rbx = n (column index)
    movq %rsi, %r12
    andq $-4, %r12                     # r12 = n & ~3

    xorl %r9d, %r9d                    # i = 0
.Lrow_loop:
    cmpq %r9, %rdi
    jle .Ldone

    leaq (%rdi,%rdi,8), %rax           # rax = m*8
    leaq (%r9,%r9,8), %r11             # r11 = i*8  (unused placeholder)
    movq %rdi, %r11
    leaq (%r9,%r9,8), %r11             # r11 = i*8
    leaq (%r11,%r11,8), %r11           # r11 = i*8? That’s wrong; recalc below.
    # Actually we need B + 8*n*i, r8 below.

    # compute B_row = B + 8*n*i
    movq %rcx, %r8
    imulq %rsi, %r9                     # r9 = i*n temporarily
    shlq $3, %r9
    addq %r9, %r8                       # r8 = B + 8*i*n
    xorl %r9d, %r9d                     # restore i

    # k = i+1
    leaq 1(%r9), %r11
    cmpq %rdi, %r11
    jge .Lscale_row
.Lk_loop:
    # compute A[k][i] pointer: A + 8*(k*m + i)
    movq %r11, %rax
    imulq %rdi, %rax                    # k*m
    addq %r9, %rax
    shlq $3, %rax
    addq %rdx, %rax                     # rax = &A[k][i]
    vbroadcastsd (%rax), %ymm2          # broadcast A[k][i]

    # B_row_k = B + 8*n*k
    movq %rcx, %r10
    movq %r11, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    addq %rax, %r10                     # r10 = B + 8*n*k

    # vector part: j = 0 to r12-1 step 4
    xorl %ebx, %ebx                     # j = 0
    cmpq %r12, %rbx
    jge .Lscalar_k

.Lvec_k:
    vmovupd (%r10,%rbx,8), %ymm3        # B[k][j..j+3]
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%r8,%rbx,8), %ymm4         # B[i][j..j+3]
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rbx,8)
    addq $4, %rbx
    cmpq %r12, %rbx
    jl .Lvec_k

.Lscalar_k:
    cmpq %rsi, %rbx
    jge .Lk_next
.Lscalar_loop:
    movsd (%r10,%rbx,8), %xmm3
    vmovddup %xmm2, %xmm3               # broadcast scalar in lower 64-bits
    # Actually above is wrong; better use scalar multiply directly
    movsd (%r10,%rbx,8), %xmm3
    mulsd %xmm2, %xmm3                  # * A[k][i]
    addsd (%r8,%rbx,8), %xmm3
    movsd %xmm3, (%r8,%rbx,8)
    incq %rbx
    cmpq %rsi, %rbx
    jl .Lscalar_loop

.Lk_next:
    incq %r11
    cmpq %rdi, %r11
    jl .Lk_loop

.Lscale_row:
    # scale row i by alpha
    xorl %ebx, %ebx
    cmpq %r12, %rbx
    jge .Lscale_scalar
.Lscale_vec:
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq $4, %rbx
    cmpq %r12, %rbx
    jl .Lscale_vec
.Lscale_scalar:
    cmpq %rsi, %rbx
    jge .Lnext_row
.Lscale_sloop:
    movsd (%r8,%rbx,8), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, (%r8,%rbx,8)
    incq %rbx
    cmpq %rsi, %rbx
    jl .Lscale_sloop

.Lnext_row:
    incq %r9
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r12
    popq %rbx
    ret
