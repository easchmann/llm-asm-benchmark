.globl trmm
.text

trmm:
    pushq %rbx
    pushq %r12

    # Preserve alpha in ymm0 (broadcast per use)
    # Compute n4 = n & -4 (number of columns that can be processed in 4-lane chunks)
    movq %rsi, %r12
    andq $-4, %r12

    # Load alpha for scalar path (low double)
    vmovsd %xmm0, %xmm0

    # Outer loop over i (rdi = i), i from 0 to m-1
    xorq %r9, %r9                     # i = 0
.Li_loop:
    cmpq %r9, %rdi                    # if i >= m, done
    jle .Ldone

    # Row i of B: base pointer = B + 8*n*i
    movq %rcx, %r8                    # r8 = row i of B
    imulq %rsi, %r9, %r10             # r10 = i*n
    leaq (%rcx,%r10,8), %r8           # r8 = B + 8*n*i

    # k loop: for k = i+1; k < m; k++
    movq %r9, %r11                    # k = i+1
    incq %r11
.Lk_loop:
    cmpq %rdi, %r11                   # if k >= m, done
    jge .Lscale

    # Load A[k][i] (scalar)
    # address: A + 8*(k*m + i)
    movq %r11, %rax
    imulq %rdi, %rax                  # k*m
    addq %r9, %rax                    # + i
    leaq (%rdx,%rax,8), %rax          # A + 8*(k*m+i)
    vmovsd (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2         # ymm2 = A[k][i] broadcast

    # Pointer to row k of B: B + 8*n*k
    movq %rcx, %r10
    imulq %rsi, %r11, %rax            # k*n
    leaq (%rcx,%rax,8), %r10          # r10 = row k of B

    # Vector part: j = 0 .. n4-1 (step 4)
    xorq %rbx, %rbx                   # j = 0
.Lvec_j:
    cmpq %r12, %rbx
    jge .Lvec_done
    vmovupd (%r8,%rbx,8), %ymm3       # B[i][j..j+3]
    vmovupd (%r10,%rbx,8), %ymm4      # B[k][j..j+3]
    vmulpd %ymm2, %ymm4, %ymm4        # A[k][i] * B[k][j..]
    vaddpd %ymm4, %ymm3, %ymm3        # B[i][j..] += ...
    vmovupd %ymm3, (%r8,%rbx,8)       # store back
    addq $4, %rbx
    jmp .Lvec_j
.Lvec_done:

    # Scalar tail: j = n4 .. n-1
.Lscalar_j:
    cmpq %rsi, %rbx
    jge .Lk_next
    vmovsd (%r8,%rbx,8), %xmm3
    vmovsd (%r10,%rbx,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    incq %rbx
    jmp .Lscalar_j

.Lk_next:
    incq %r11
    jmp .Lk_loop

.Lscale:
    # Scale row i by alpha (vector part)
    xorq %rbx, %rbx
.Lscale_vec:
    cmpq %r12, %rbx
    jge .Lscale_vec_done
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq $4, %rbx
    jmp .Lscale_vec
.Lscale_vec_done:
    # Scalar tail
.Lscale_scalar:
    cmpq %rsi, %rbx
    jge .Lscale_done
    vmovsd (%r8,%rbx,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    incq %rbx
    jmp .Lscale_scalar
.Lscale_done:

    # next i
    incq %r9
    jmp .Li_loop

.Ldone:
    vzeroupper
    popq %r12
    popq %rbx
    ret
