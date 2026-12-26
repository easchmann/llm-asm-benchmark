.section .text
.globl syrk
.type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V AMD64 ABI: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A

syrk:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %r12               # n
    movq %rsi, %r13               # m
    movq %rdx, %r14               # C
    movq %rcx, %r15               # A

    # Keep alpha and beta in xmm2, xmm3 (caller-saved, safe to modify)
    movsd %xmm0, %xmm2            # alpha
    movsd %xmm1, %xmm3            # beta

    xorq %rbx, %rbx               # i = 0

.Li_loop:
    cmpq %r12, %rbx               # i < n ?
    jge .Ldone

    xorq %rcx, %rcx               # j = 0

.Lj_loop:
    cmpq %rbx, %rcx               # j <= i ?
    jg .Lnext_i

    # Compute pointers to rows i and j of A
    movq %r13, %r8                # m
    imulq %rbx, %r8               # i*m
    leaq (%r15, %r8, 8), %r10     # A_i = A + i*m*8

    movq %r13, %r8                # m
    imulq %rcx, %r8               # j*m
    leaq (%r15, %r8, 8), %r11     # A_j = A + j*m*8

    # Initialize accumulation
    vxorpd %ymm5, %ymm5, %ymm5    # vector accumulator
    xorpd %xmm4, %xmm4            # scalar accumulator (for remainder)

    xorq %rdx, %rdx               # k = 0

    # ---- Vector loop (4 doubles at a time) ----
    movq %r13, %r8
    andq $-4, %r8                 # m4 = m & ~3
    cmpq %r8, %rdx
    jge .Lscalar_loop

.Lvector_loop:
    vmovupd (%r10, %rdx, 8), %ymm0
    vmovupd (%r11, %rdx, 8), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm5
    addq $4, %rdx
    cmpq %r8, %rdx
    jl .Lvector_loop

    # Horizontal sum of ymm5 into xmm4[0]
    vextractf128 $1, %ymm5, %xmm6
    vaddpd %xmm5, %xmm6, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm6
    vaddpd %xmm4, %xmm6, %xmm4

    jmp .Lafter_scalar

.Lscalar_loop:
    cmpq %r13, %rdx               # k < m ?
    jge .Lafter_scalar
.Lscalar_body:
    movsd (%r10, %rdx, 8), %xmm0
    mulsd (%r11, %rdx, 8), %xmm0
    addsd %xmm0, %xmm4            # sum += A_i[k] * A_j[k]
    incq %rdx
    cmpq %r13, %rdx
    jl .Lscalar_body

.Lafter_scalar:
    # Now xmm4[0] contains the dot product.

    # Compute index = i*n + j
    movq %r12, %r8
    imulq %rbx, %r8               # i*n
    addq %rcx, %r8                # i*n + j

    # Update C[i*n+j] = beta * C[i*n+j] + alpha * sum
    movsd (%r14, %r8, 8), %xmm0   # load C
    mulsd %xmm3, %xmm0            # beta * C
    mulsd %xmm2, %xmm4            # alpha * sum
    addsd %xmm4, %xmm0            # beta*C + alpha*sum
    movsd %xmm0, (%r14, %r8, 8)   # store updated C

    incq %rcx                     # j++
    jmp .Lj_loop

.Lnext_i:
    incq %rbx                     # i++
    jmp .Li_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size syrk, .-syrk

.section .note.GNU-stack,"",@progbits
