.text
.globl syrk
.type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

syrk:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments
    mov %rdi, %r8      # n
    mov %rsi, %r9      # m
    mov %rdx, %r10     # C
    mov %rcx, %r11     # A

    # Check if m == 0 or n == 0 (not needed per spec, but safe)
    test %r8, %r8
    jz .done
    test %r9, %r9
    jz .alpha_beta_only

    # scalar constants
    vbroadcastsd %xmm0, %ymm2   # ymm2 = alpha broadcast
    vbroadcastsd %xmm1, %ymm3   # ymm3 = beta broadcast

    # Loop over i rows of C
    xor %r12, %r12              # i = 0
.Lloop_i:
    # Compute row pointer for A: A + i*m
    mov %r9, %rax
    imul %r12, %rax
    lea (%r11,%rax,8), %r13     # r13 = A + i*m*8

    # C row pointer: C + i*n
    mov %r8, %rax
    imul %r12, %rax
    lea (%r10,%rax,8), %r14     # r14 = C + i*n*8

    # Loop over columns j = 0 .. i
    xor %r15, %r15              # j = 0
.Lloop_j:
    # C[i*n + j] update:
    # sum = 0
    vxorpd %ymm4, %ymm4, %ymm4  # accumulator ymm4 = 0
    xor %rbx, %rbx              # k = 0

    # Loop over k = 0 .. m-1
.Lloop_k:
    # Load A[i*m + k] and A[j*m + k]
    mov %rbx, %rax
    imul %r9, %r15              # j*m
    add %rax, %r15              # j*m + k  -- careful: overwrite r15
    mov %r15, %rbx              # restore? Actually we need rbx as k loop.
    # Save j in a safe register
    # We'll keep j in r15, but here we need both j and k.
    # Let's use rdx as j temporarily.
    mov %r15, %rdx              # save j in rdx

    # Need to compute address for A[j*m + k]
    mov %r9, %rax
    imul %rdx, %rax
    add %rbx, %rax
    lea (%r11,%rax,8), %rax     # &A[j*m + k]

    # Load A[i*m + k] and A[j*m + k]
    # Wait: we have r13 = &A[i*m+0], but need offset by k.
    vbroadcastsd (%r13,%rbx,8), %ymm5   # a_i
    vbroadcastsd (%rax), %ymm6          # a_j
    vmulpd %ymm5, %ymm6, %ymm7
    vaddpd %ymm7, %ymm4, %ymm4

    inc %rbx
    cmp %r9, %rbx
    jl .Lloop_k

    # Now sum is in ymm4 (but only low element relevant; however we use scalars)
    # We only need the scalar from ymm4[0], so extract
    vmovapd %ymm4, %ymm5
    vpermilpd $0, %ymm5, %ymm5
    vmovapd %ymm5, %xmm6        # scalar sum

    # Now load C[i*n+j]
    mov %r15, %rax              # j
    mov %r8, %rdx
    imul %r12, %rdx             # i*n
    add %rax, %rdx              # i*n + j
    vmovsd (%r14,%rdx,8), %xmm7 # C element

    # C = alpha*sum + beta*C
    vfnmadd213sd %xmm7, %xmm6, %xmm0? 
    # Use: beta*C + alpha*sum
    # vfmadd231sd: dest = src1*src2 + dest
    # We can use:
    vxorps %xmm8, %xmm8, %xmm8
    vfmadd231sd %xmm6, %xmm2, %xmm8  # alpha*sum
    vfmadd231sd %xmm7, %xmm3, %xmm8  # beta*C
    # store
    vmovsd %xmm8, (%r14,%rdx,8)

    inc %r15
    cmp %r12, %r15
    jle .Lloop_j

    inc %r12
    cmp %r8, %r12
    jl .Lloop_i

    jmp .done

.alpha_beta_only:
    # only apply beta*C to lower triangle
    # Since alpha* A*A^T is zero if m=0, but n,m>=1, so n/a
    # Just apply beta scaling
    xor %r12, %r12
.Lloop_i2:
    xor %r15, %r15
.Lloop_j2:
    # C[i*n+j] *= beta
    mov %r15, %rax
    mov %r8, %rdx
    imul %r12, %rdx
    add %rax, %rdx
    vmovsd (%r10,%rdx,8), %xmm7
    vmulsd %xmm1, %xmm7, %xmm8
    vmovsd %xmm8, (%r10,%rdx,8)
    inc %r15
    cmp %r12, %r15
    jle .Lloop_j2
    inc %r12
    cmp %r8, %r12
    jl .Lloop_i2

.done:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size syrk, .-syrk
