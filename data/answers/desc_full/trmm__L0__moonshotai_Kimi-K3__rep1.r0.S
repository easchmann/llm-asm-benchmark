.text
.globl trmm
.type trmm, @function
trmm:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    vunpcklpd %xmm0, %xmm0, %xmm14      # xmm14 = [alpha, alpha]
    vinsertf128 $1, %xmm14, %ymm14, %ymm14

    movq %rdi, %r8          # rows remaining
    movq %rcx, %r10         # current B element pointer; starts at B[0]
    movq %rdx, %r11         # diagonal pointer A[i*m + i] for current row

.Lrow:
    movq %rsi, %r9          # columns remaining in this row

.Lcol:
    cmpq $4, %r9
    jb .Ltail

    vmovupd (%r10), %ymm1
    movq %r8, %rcx
    decq %rcx               # number of k terms: k = i+1 ... m-1
    je .Lscale4
    movq %r11, %rax         # A diagonal for row i
    movq %r10, %rdx         # B[i*n + j]
.Lk4:
    lea (%rax,%rdi,8), %rax # A[k*m + i]
    lea (%rdx,%rsi,8), %rdx # B[k*n + j]
    vbroadcastsd (%rax), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    decq %rcx
    jne .Lk4
.Lscale4:
    vmulpd %ymm14, %ymm1, %ymm1
    vmovupd %ymm1, (%r10)
    addq $32, %r10
    subq $4, %r9
    jmp .Lcol

.Ltail:
    testq %r9, %r9
    je .Lrowdone
    vmovsd (%r10), %xmm1
    movq %r8, %rcx
    decq %rcx
    je .Lscale1
    movq %r11, %rax
    movq %r10, %rdx
.Lk1:
    lea (%rax,%rdi,8), %rax
    lea (%rdx,%rsi,8), %rdx
    vmovsd (%rax), %xmm2
    vmovsd (%rdx), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    decq %rcx
    jne .Lk1
.Lscale1:
    vmulsd %xmm14, %xmm1, %xmm1
    vmovsd %xmm1, (%r10)
    addq $8, %r10
    decq %r9
    jmp .Ltail

.Lrowdone:
    decq %r8
    je .Ldone
    lea (%r11,%rdi,8), %r11 # next diagonal: i(m+1) -> (i+1)(m+1)
    addq $8, %r11
    jmp .Lrow

.Ldone:
    vzeroupper
    ret
.size trmm, .-trmm
.section .note.GNU-stack,"",@progbits
