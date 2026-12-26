    .text
    .globl atax
    .type atax, @function

atax:
    # void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
    # Args: m=rdi, n=rsi, A=rdx, x=rcx, y=r8, tmp=r9
    # Save args to callee-saved registers
    mov     r12, rdx      # r12 = A
    mov     r13, rcx      # r13 = x
    mov     r14, r8       # r14 = y
    mov     r15, r9       # r15 = tmp
    mov     r10, rdi      # r10 = m
    mov     r11, rsi      # r11 = n

    # Compute n & -4 (round down to multiple of 4) for vector part
    mov     r12, r11      # r12 = n
    and     r12, -4       # r12 = n & -4 (vector count)
    # r13 will be used for vector loop bounds

    # Clear y: y[0..n-1] = 0
    # We'll use scalar loop since alignment isn't guaranteed
    test    r11, r11
    jle     .Lphase1
    vxorpd  xmm0, xmm0, xmm0
    mov     r13, r14      # r13 = y
    mov     rcx, r11      # rcx = count
.Lclear_loop:
    vmovsd  (r13), xmm0
    add     r13, 8
    dec     rcx
    jnz     .Lclear_loop

.Lphase1:
    # tmp[i] = dot(A[i], x) for i in 0..m-1
    test    r10, r10
    jle     .Lphase2
    mov     rdx, r12      # rdx = &A[0] (current row start)
    mov     r9, r15       # r9 = &tmp[0]
    mov     r12, r15      # r12 = tmp (reuse)

.Lrow_loop:
    # Compute dot product for this row
    mov     rax, r13      # rax = &x[0]
    vxorpd  xmm0, xmm0, xmm0
    mov     rcx, r11      # rcx = n (total columns)
    mov     r13, r12      # r13 = n & -4 (vector part count)

    # Vector part: process 4 doubles at a time
    test    r13, r13
    je      .Ldot_scalar_start
.Ldot_vec:
    vmovupd ymm1, (rdx)
    vmovupd ymm2, (rax)
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add     rdx, 32
    add     rax, 32
    sub     r13, 4
    jnz     .Ldot_vec

    # Reduce 4 lanes to scalar
    vmovshdup ymm1, ymm0      # lanes: [d1,d1,d3,d3]
    vextractf128 xmm1, ymm0, 1  # xmm1 = [d2,d3,d1,d2]
    vaddpd    xmm1, xmm1, xmm0 # xmm1 = [d0+d2, d1+d3, ...]
    vextractf128 xmm0, ymm1, 1 # xmm0 = [d1+d3, d1+d3, ...]
    vaddpd    xmm0, xmm0, xmm1 # xmm0 = [d0+d1+d2+d3, ...]

.Ldot_scalar_start:
    # Scalar part: remaining columns
    # rdx has been advanced by 32*(n&-4)/4 = 8*(n&-4)
    # rax similarly
    mov     rcx, r11      # rcx = n
    # Compute how many scalar iterations: n - (n&-4)
    mov     r13, r11
    and     r13, -4
    sub     rcx, r13      # rcx = n % 4

    test    rcx, rcx
    jz      .Ldot_done

.Ldot_scalar:
    vmovsd  xmm1, (rdx)
    vmovsd  xmm2, (rax)
    vmulsd  xmm1, xmm1, xmm2
    vaddsd  xmm0, xmm0, xmm1
    add     rdx, 8
    add     rax, 8
    dec     rcx
    jnz     .Ldot_scalar

.Ldot_done:
    vmovsd  (r9), xmm0

    # Advance to next row
    mov     rax, r11
    shl     rax, 3
    add     rdx, rax
    add     r9, 8
    dec     r10
    jnz     .Lrow_loop

.Lphase2:
    # y[j] += A[i][j] * tmp[i] for all i, for each j
    # We iterate over j (columns) and for each j, sum over i (rows)
    test    r11, r11
    jle     .Lcleanup

    # Precompute n*8 for stride
    mov     r12, r11
    shl     r12, 3          # r12 = n*8

    mov     rcx, r11        # rcx = j = 0..n-1

.Lcol_loop:
    vxorpd  xmm0, xmm0, xmm0
    # For this column j, we need to access A[i*n + j] for i=0..m-1
    # A[i*n + j] = A + i*(n*8) + j*8
    mov     rdx, r14        # rdx = A + j*8 (base for this column)
    # Wait, r14 is y. We need A.
    # Let me restructure: save A in a register
    # Actually, let's use r14 for A in this phase
    # But we saved A in r12 initially. Let's use a different approach.
    # 
    # Let me restart this section with clearer register usage.

    .previous
    # This approach is getting complex. Let me rewrite the whole function more carefully.

    .text
    .globl atax
    .type atax, @function

atax:
    # void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
    # Args: m=rdi, n=rsi, A=rdx, x=rcx, y=r8, tmp=r9

    # Save all arguments to callee-saved registers
    mov     r12, rdi      # r12 = m
    mov     r13, rsi      # r13 = n
    mov     r14, rdx      # r14 = A
    mov     r15, rcx      # r15 = x
    # y and tmp are in r8 and r9, which are caller-saved, but we need them throughout
    # Let's save them to other registers
    mov     rax, r8       # rax = y
    mov     rbx, r9       # rbx = tmp

    # Clear y: y[0..n-1] = 0
    test    r13, r13
    jle     .Lphase1
    vxorpd  xmm0, xmm0, xmm0
    mov     rcx, rax      # rcx = y
    mov     rdx, r13      # rdx = n
.Lclear_loop:
    vmovsd  (rcx), xmm0
    add     rcx, 8
    dec     rdx
    jnz     .Lclear_loop

.Lphase1:
    # tmp[i] = dot(A[i], x) for i in 0..m-1
    test    r12, r12
    jle     .Lphase2
    mov     rcx, r14      # rcx = &A[0] (current row start)
    mov     rdx, rbx      # rdx = &tmp[0]

.Lrow_loop:
    # Compute dot product for row i
    mov     rsi, r15      # rsi = &x[0]
    vxorpd  xmm0, xmm0, xmm0
    mov     rax, r13      # rax = n

    # Vector part: 4 doubles at a time
    mov     rbx, r13
    and     rbx, -4       # rbx = n & -4
    test    rbx, rbx
    jz      .Ldot_scalar_start

.Ldot_vec:
    vmovupd ymm1, (rcx)
    vmovupd ymm2, (rsi)
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add     rcx, 32
    add     rsi, 32
    sub     rbx, 4
    jnz     .Ldot_vec

    # Reduce 4 lanes to scalar in xmm0
    vmovshdup ymm1, ymm0
    vextractf128 xmm1, ymm0, 1
    vaddpd    xmm1, xmm1, xmm0
    vextractf128 xmm0, ymm1, 1
    vaddpd    xmm0, xmm0, xmm1

.Ldot_scalar_start:
    # Scalar part: remaining n%4 doubles
    mov     rbx, r13
    and     rbx, 3        # rbx = n % 4
    test    rbx, rbx
    jz      .Ldot_done

.Ldot_scalar:
    vmovsd  xmm1, (rcx)
    vmovsd  xmm2, (rsi)
    vmulsd  xmm1, xmm1, xmm2
    vaddsd  xmm0, xmm0, xmm1
    add     rcx, 8
    add     rsi, 8
    dec     rbx
    jnz     .Ldot_scalar

.Ldot_done:
    vmovsd  (rdx), xmm0

    # Advance to next row
    mov     rsi, r13
    shl     rsi, 3
    add     rcx, rsi
    add     rdx, 8
    dec     r12
    jnz     .Lrow_loop

.Lphase2:
    # y[j] += sum_i A[i][j] * tmp[i] for j = 0..n-1
    # For each column j, iterate over rows i
    test    r13, r13
    jle     .Lcleanup

    # Precompute stride = n * 8
    mov     r12, r13
    shl     r12, 3          # r12 = n*8

    mov     rcx, rax        # rcx = y
    mov     rdx, r14        # rdx = A
    mov     rbx, rbx        # rbx = tmp (already saved)

    mov     rsi, r13        # rsi = n (loop counter for columns)
    xor     r12d, r12d      # r12 = 0 (column index)

.Lcol_loop:
    vxorpd  xmm0, xmm0, xmm0

    # For column j=r12, iterate over all rows i
    mov     rax, r14                # rax = A + j*8 (start of column j)
    lea     rax, [rax + r12*8]
    mov     rdx, rbx                # rdx = tmp
    mov     rcx, r13                # Wait, r13 is n. We need m for row count.
    # We lost m. Let me save m properly.

    .previous
    # I'm making mistakes with register allocation. Let me start over with a cleaner approach.

    .text
    .globl atax
    .type atax, @function

atax:
    # void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
    # Args: m=rdi, n=rsi, A=rdx, x=rcx, y=r8, tmp=r9

    mov     r12, rdi      # r12 = m
    mov     r13, rsi      # r13 = n
    mov     r14, rdx      # r14 = A
    mov     r15, rcx      # r15 = x
    mov     r12d, r8      # Save y pointer - wait, this truncates. Use mov r12, r8
    # Let me use consistent 64-bit moves
    mov     r12, rdi      # r12 = m
    mov     r13, rsi      # r13 = n
    mov     r14, rdx      # r14 = A
    mov     r15, rcx      # r15 = x
    mov     r8, r8        # y stays in r8
    mov     r9, r9        # tmp stays in r9

    # Clear y: y[0..n-1] = 0
    test    r13, r13
    jle     .Lphase1
    vxorpd  xmm0, xmm0, xmm0
    mov     rcx, r8       # rcx = y pointer
    mov     rdx, r13      # rdx = count
.Lclear_loop:
    vmovsd  (rcx), xmm0
    add     rcx, 8
    dec     rdx
    jnz     .Lclear_loop

.Lphase1:
    # tmp[i] = dot(A[i], x) for i in 0..m-1
    test    r12, r12
    jle     .Lphase2
    mov     rcx, r14      # rcx = &A[0]
    mov     rdx, r9       # rdx = &tmp[0]

.Lrow_loop:
    mov     rsi, r15      # rsi = &x[0]
    vxorpd  xmm0, xmm0, xmm0

    # Vector part
    mov     rax, r13
    and     rax, -4       # rax = n & -4
    test    rax, rax
    jz      .Ldot_scalar_start

.Ldot_vec:
    vmovupd ymm1, (rcx)
    vmovupd ymm2, (rsi)
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add     rcx, 32
    add     rsi, 32
    sub     rax, 4
    jnz     .Ldot_vec

    # Reduce ymm0 to scalar
    vmovshdup ymm1, ymm0
    vextractf128 xmm1, ymm0, 1
    vaddpd    xmm1, xmm1, xmm0
    vextractf128 xmm0, ymm1, 1
    vaddpd    xmm0, xmm0, xmm1

.Ldot_scalar_start:
    mov     rax, r13
    and     rax, 3        # rax = n % 4
    test    rax, rax
    jz      .Ldot_done

.Ldot_scalar:
    vmovsd  xmm1, (rcx)
    vmovsd  xmm2, (rsi)
    vmulsd  xmm1, xmm1, xmm2
    vaddsd  xmm0, xmm0, xmm1
    add     rcx, 8
    add     rsi, 8
    dec     rax
    jnz     .Ldot_scalar

.Ldot_done:
    vmovsd  (rdx), xmm0

    # Advance
    mov     rsi, r13
    shl     rsi, 3
    add     rcx, rsi
    add     rdx, 8
    dec     r12
    jnz     .Lrow_loop

.Lphase2:
    # y[j] += sum_i A[i*n + j] * tmp[i]
    # For each column j (0 to n-1), sum over rows i (0 to m-1)
    test    r13, r13
    jle     .Lcleanup

    # stride = n * 8
    mov     r12, r13
    shl     r12, 3

    mov     rcx, r8       # rcx = y
    mov     rdx, r14      # rdx = A
    mov     r15, r9       # r15 = tmp

    xor     rsi, rsi      # rsi = j (column index)

.Lcol_loop:
    vxorpd  xmm0, xmm0, xmm0

    # For column j, iterate over rows
    mov     rax, rdx
    lea     rax, [rax + rsi*8]   # rax = &A[j]
    mov     rbx, r15              # rbx = tmp
    mov     rcx, r12              # Wait, r12 is stride. We need row count = m

    # I need m. Let me save m in a different register.
    # Let me use r11 for m
    mov     r11, r12      # No, r12 is stride now.

    # I'm confusing myself. Let me use clear naming:
    # m, n, A, x, y, tmp
    # Use r12=m, r13=n, r14=A, r15=x
    # y in r8, tmp in r9
    # Use rax, rbx, rcx, rdx, rsi, rdi as temporaries

    # Let me redo from scratch with this register map:
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = x
    # r8  = y
    # r9  = tmp

    .previous

    .text
    .globl atax
    .type atax, @function

atax:
    mov     r12, rdi      # m
    mov     r13, rsi      # n
    mov     r14, rdx      # A
    mov     r15, rcx      # x
    # r8 = y, r9 = tmp

    # Clear y
    test    r13, r13
    jle     .Lphase1
    vxorpd  xmm0, xmm0, xmm0
    mov     rcx, r8
    mov     rdx, r13
.Lclear:
    vmovsd  (rcx), xmm0
    add     rcx, 8
    dec     rdx
    jnz     .Lclear

.Lphase1:
    # Compute tmp[i] = A[i] . x
    test    r12, r12
    jle     .Lphase2
    mov     rcx, r14      # A row pointer
    mov     rdx, r9       # tmp pointer

.Lrow:
    mov     rsi, r15      # x pointer
    vxorpd  xmm0, xmm0, xmm0

    # Vector dot product
    mov     rax, r13
    and     rax, -4
    test    rax, rax
    jz      .Lds
.Ldv:
    vmovupd ymm1, (rcx)
    vmovupd ymm2, (rsi)
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add     rcx, 32
    add     rsi, 32
    sub     rax, 4
    jnz     .Ldv
    vmovshdup ymm1, ymm0
    vextractf128 xmm1, ymm0, 1
    vaddpd xmm1, xmm1, xmm0
    vextractf128 xmm0, ymm1, 1
    vaddpd xmm0, xmm0, xmm1

.Lds:
    mov     rax, r13
    and     rax, 3
    test    rax, rax
    jz      .Lrd
.Ldsc:
    vmovsd xmm1, (rcx)
    vmovsd xmm2, (rsi)
    vmulsd xmm1, xmm1, xmm2
    vaddsd xmm0, xmm0, xmm1
    add rcx, 8
    add rsi, 8
    dec rax
    jnz .Ldsc

.Lrd:
    vmovsd (rdx), xmm0

    # Advance row
    mov rsi, r13
    shl rsi, 3
    add rcx, rsi
    add rdx, 8
    dec r12
    jnz .Lrow

.Lphase2:
    # y[j] = sum_i A[i][j] * tmp[i]
    test r13, r13
    jle .Lend

    mov r12, r13
    shl r12, 3    # r12 = n*8 (stride)

    mov rcx, r8   # rcx = y
    mov rdx, r14  # rdx = A
    mov r15, r9   # r15 = tmp
    xor rsi, rsi  # rsi = j

.Lcol:
    vxorpd xmm0, xmm0, xmm0

    # Sum over rows for this column
    lea rax, [rdx + rsi*8]  # rax = &A[j]
    mov rbx, r15             # rbx = tmp
    mov rdx, r12             # Save stride temporarily? No, we need it.
    # Let's use r11 for the row count loop
    mov r11, r12             # r11 = m? No, r12 is stride now.
    # I need to save m. Let me use r11 = m
    mov r11, [rip + r12]     # No, that's wrong.

    # I've lost track. Let me use a simpler approach:
    # Keep m in r11 throughout

    .previous

    .text
    .globl atax
    .type atax, @function

atax:
    # m=rdi, n=rsi, A=rdx, x=rcx, y=r8, tmp=r9
    mov r11, rdi      # m
    mov r12, rsi      # n
    mov r13, rdx      # A
    mov r14, rcx      # x
    # r8 = y, r9 = tmp

    # Clear y
    test r12, r12
    jle .Lp1
    vxorpd xmm0, xmm0, xmm0
    mov rcx, r8
    mov rdx, r12
.Lclr:
    vmovsd (rcx), xmm0
    add rcx, 8
    dec rdx
    jnz .Lclr

.Lp1:
    # tmp[i] = A[i] . x
    test r11, r11
    jle .Lp2
    mov rcx, r13
    mov rdx, r9

.Lrl:
    mov rsi, r14
    vxorpd xmm0, xmm0, xmm0

    mov rax, r12
    and rax, -4
    test rax, rax
    jz .Lds
.Ldv:
    vmovupd ymm1, (rcx)
    vmovupd ymm2, (rsi)
    vmulpd ymm1, ymm1, ymm2
    vaddpd ymm0, ymm0, ymm1
    add rcx, 32
    add rsi, 32
    sub rax, 4
    jnz .Ldv
    vmovshdup ymm1, ymm0
    vextractf128 xmm1, ymm0, 1
    vaddpd xmm1, xmm1, xmm0
    vextractf128 xmm0, ymm1, 1
    vaddpd xmm0, xmm0, xmm1

.Lds:
    mov rax, r12
    and rax, 3
    test rax, rax
    jz .Lrd
.Ldsc:
    vmovsd xmm1, (rcx)
    vmovsd xmm2, (rsi)
    vmulsd xmm1, xmm1, xmm2
    vaddsd xmm0, xmm0, xmm1
    add rcx, 8
    add rsi, 8
    dec rax
    jnz .Ldsc

.Lrd:
    vmovsd (rdx), xmm0

    mov rsi, r12
    shl rsi, 3
    add rcx, rsi
    add rdx, 8
    dec r11
    jnz .Lrl

.Lp2:
    # y[j] = sum_i A[i][j] * tmp[i]
    test r12, r12
    jle .Lend

    mov rax, r12
    shl rax, 3    # rax = n*8
    mov rcx, r8   # rcx = y
    mov rdx, r13  # rdx = A
    mov rsi, r9   # rsi = tmp
    xor r10, r10  # r10 = j

.Lcl:
    vxorpd xmm0, xmm0, xmm0
    lea rbx, [rdx + r10*8]
    mov r11, r11  # m (row count)
    xor r9d, r9d  # r9 = i (use r9d to zero upper, but r9 is tmp... conflict)
    # Let me use r15 for the inner loop counter
    xor r15d, r15d

.Lir:
    vmovsd xmm1, (rbx)
    vmovsd xmm2, (rsi)
    vmulsd xmm1, xmm1, xmm2
    vaddsd xmm0, xmm0, xmm1
    add rbx, rax
    add rsi, 8
    inc r15
    cmp r15, r11
    jb .Lir

    vmovsd (rcx), xmm0
    add rcx, 8
    inc r10
    cmp r10, r12
    jb .Lcl

.Lend:
    vzeroupper
    ret

    .section .note.GNU-stack, "", @progbits
