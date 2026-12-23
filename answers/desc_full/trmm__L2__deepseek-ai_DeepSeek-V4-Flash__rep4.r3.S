/* trmm: B = alpha * A^T * B
 * A is m x m unit lower triangular, row-major
 * B is m x n, row-major, input/output
 * A^T B: element (i,j) = sum_{k=i}^{m-1} A[k][i] * B[k][j]
 * Since A is lower triangular, A^T is upper triangular
 * A[k][i] for k > i is stored at A[k*m + i]
 * Diagonal of A is 1 (not stored), so we handle k=i separately
 */

.text
.globl trmm
.type trmm, @function

trmm:
    # rdi = m, rsi = n, xmm0 = alpha
    # rdx = A, rcx = B
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    subq    $8, %rsp           # align stack

    # Save alpha on stack (since we need it across loops)
    movsd   %xmm0, (%rsp)

    movq    %rdi, %r10         # r10 = m
    movq    %rsi, %r11         # r11 = n

    # We'll iterate i from 0 to m-1 (rows of output)
    xorq    %r8, %r8           # i = 0
.Li_loop:
    # Compute B[i][j] for j = 0..n-1
    # B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
    
    # Get pointer to B[i][0]
    leaq    (%rcx,%r8,8), %r13 # r13 = &B[i][0]
    
    # Load alpha and broadcast
    vbroadcastsd (%rsp), %ymm7  # ymm7 = alpha replicated
    
    # First, multiply B[i][*] by alpha
    xorq    %r15, %r15         # j = 0
.Lalpha_loop:
    # Handle remainder - check if we have at least 4 elements
    movq    %r11, %rax
    subq    %r15, %rax         # remaining elements
    cmpq    $4, %rax
    jl      .Lalpha_scalar
    
    vmovupd (%r13,%r15,8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r15,8)
    addq    $4, %r15
    jmp     .Lalpha_loop
    
.Lalpha_scalar:
    cmpq    %r11, %r15
    jge     .Lalpha_done
    vmovsd  (%r13,%r15,8), %xmm0
    vmulsd  (%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r15,8)
    incq    %r15
    jmp     .Lalpha_scalar
    
.Lalpha_done:
    
    # Now handle k = i+1 .. m-1: add alpha * A[k][i] * B[k][*]
    movq    %r8, %r9           # k = i+1
    incq    %r9
    cmpq    %r10, %r9
    jge     .Lnext_i           # if no strictly lower entries

.Lk_loop:
    # A[k][i] = A[k*m + i]
    movq    %r9, %rax
    imulq   %r10, %rax         # rax = k*m
    addq    %r8, %rax          # + i
    leaq    (%rdx,%rax,8), %rax    # &A[k][i]
    vmovsd  (%rax), %xmm0      # xmm0 = A[k][i]
    vbroadcastsd %xmm0, %ymm0  # replicate to 4 doubles
    
    # Also load alpha and multiply: alpha * A[k][i]
    vbroadcastsd (%rsp), %ymm1  # alpha
    vmulpd  %ymm0, %ymm1, %ymm0  # ymm0 = alpha * A[k][i]

    # B[k] row base
    movq    %r9, %rax
    imulq   %r11, %rax         # k*n
    leaq    (%rcx,%rax,8), %rax    # &B[k][0]

    # Update B[i][j] += alpha * A[k][i] * B[k][j] for j
    xorq    %r15, %r15         # j = 0
.Lupdate_loop:
    # Check if we have at least 4 elements
    movq    %r11, %rdx
    subq    %r15, %rdx
    cmpq    $4, %rdx
    jl      .Lupdate_scalar
    
    vmovupd (%r13,%r15,8), %ymm1   # B[i][j]
    vmovupd (%rax,%r15,8), %ymm2   # B[k][j]
    vmulpd  %ymm0, %ymm2, %ymm2    # alpha*A[k][i]*B[k][j]
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%r15,8)
    addq    $4, %r15
    jmp     .Lupdate_loop
    
.Lupdate_scalar:
    cmpq    %r11, %r15
    jge     .Lupdate_done
    vmovsd  (%r13,%r15,8), %xmm1   # B[i][j]
    vmovsd  (%rax,%r15,8), %xmm2   # B[k][j]
    vmulsd  %xmm0, %xmm2, %xmm2    # alpha*A[k][i]*B[k][j]
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%r15,8)
    incq    %r15
    jmp     .Lupdate_scalar
    
.Lupdate_done:
    incq    %r9
    cmpq    %r10, %r9
    jl      .Lk_loop

.Lnext_i:
    incq    %r8                # i++
    cmpq    %r10, %r8
    jl      .Li_loop

.Ldone:
    vzeroupper
    addq    $8, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
