    .text
    .globl atax
    .type atax,@function
atax:
    # SysV args: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12      # m
    mov %rsi, %r13      # n
    mov %rdx, %r14      # A
    mov %rcx, %r15      # x
    mov %r8,  %rbx      # y
    # r9 already holds tmp, keep as is

    # --- zero y[0..n-1] ---
    xor %rax, %rax
    pxor %xmm0, %xmm0
.Lzero_loop:
    cmp %r13, %rax
    jge .Lzero_done
    movsd %xmm0, (%rbx,%rax,8)
    inc %rax
    jmp .Lzero_loop
.Lzero_done:

    xor %rcx, %rcx          # i = 0
.Louter_loop:
    cmp %r12, %rcx
    jge .Louter_done

    # compute pointer to row A[i*n]
    mov %rcx, %rax
    imul %r13, %rax         # rax = i*n
    lea (%r14,%rax,8), %rdx # rdx = &A[i*n]

    # --- tmp[i] = dot(A[i,:], x) ---
    pxor %xmm1, %xmm1
    xor %rsi, %rsi          # j = 0
.Ldot_loop:
    cmp %r13, %rsi
    jge .Ldot_done
    movsd (%rdx,%rsi,8), %xmm2
    movsd (%r15,%rsi,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %rsi
    jmp .Ldot_loop
.Ldot_done:
    movsd %xmm1, (%r9,%rcx,8)

    # --- y[j] += A[i,j] * tmp[i] ---
    xor %rsi, %rsi          # j = 0
.Laxpy_loop:
    cmp %r13, %rsi
    jge .Laxpy_done
    movsd (%rdx,%rsi,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%rbx,%rsi,8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rbx,%rsi,8)
    inc %rsi
    jmp .Laxpy_loop
.Laxpy_done:

    inc %rcx
    jmp .Louter_loop
.Louter_done:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size atax, .-atax
