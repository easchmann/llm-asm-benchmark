.globl trmm
.text
trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    testq %rdi, %rdi
    jle .Lepilogue
    testq %rsi, %rsi
    jle .Lepilogue

    vbroadcastsd %xmm0, %ymm15      # ymm15 = alpha (broadcast to 4 lanes)

    movq %rdi, %r8                  # r8 = m
    movq %rsi, %r9                  # r9 = n
    movq %rdx, %r10                 # r10 = A
    movq %rcx, %r11                 # r11 = B

    xorq %r12, %r12                 # i = 0
.Louter:
    cmp %r8, %r12
    jge .Lepilogue                  # if i >= m, done

    # row_i_ptr = B + i*n*8
    movq %r12, %rax
    imulq %r9, %rax
    leaq (%r11,%rax,8), %r13

    leaq 1(%r12), %r14               # k = i + 1
.Linner_k:
    cmp %r8, %r14
    jge .Lscale                      # if k >= m, scale row and finish this i

    # a = A[k*m + i]
    movq %r14, %rax
    imulq %r8, %rax
    addq %r12, %rax
    movsd (%r10,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # row_k_ptr = B + k*n*8
    movq %r14, %rax
    imulq %r9, %rax
    leaq (%r11,%rax,8), %rbx

    movq %r9, %r15                   # j count = n
    movq %r13, %rdx                  # dst ptr (row i)
    movq %rbx, %rcx                  # src ptr (row k)
.Lvec4:
    cmpq $4, %r15
    jl .Lvec1
    vmovupd (%rdx), %ymm2
    vmovupd (%rcx), %ymm3
    vmulpd %ymm1, %ymm3, %ymm4        # ymm4 = a * row_k_chunk
    vaddpd %ymm4, %ymm2, %ymm2        # ymm2 += ymm4
    vmovupd %ymm2, (%rdx)
    addq $32, %rdx
    addq $32, %rcx
    subq $4, %r15
    jmp .Lvec4
.Lvec1:
    testq %r15, %r15
    jz .Lnext_k
    movsd (%rdx), %xmm2
    movsd (%rcx), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rdx)
    addq $8, %rdx
    addq $8, %rcx
    decq %r15
    jmp .Lvec1
.Lnext_k:
    incq %r14
    jmp .Linner_k

.Lscale:
    movq %r9, %r15
    movq %r13, %rdx
.Lscale4:
    cmpq $4, %r15
    jl .Lscale1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm15, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    addq $32, %rdx
    subq $4, %r15
    jmp .Lscale4
.Lscale1:
    testq %r15, %r15
    jz .Lnext_i
    movsd (%rdx), %xmm2
    mulsd %xmm15, %xmm2
    movsd %xmm2, (%rdx)
    addq $8, %rdx
    decq %r15
    jmp .Lscale1
.Lnext_i:
    incq %r12
    jmp .Louter

.Lepilogue:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
