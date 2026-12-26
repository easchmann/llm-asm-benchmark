    .text
    .globl cg
    .type cg, @function

cg:
    # Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    mov     %rsp, %rbp
    
    # Stack alignment: after 6 pushes (48 bytes), rsp is 8 mod 16
    # Need to align to 16 bytes for SSE instructions
    and     $~15, %rsp
    sub     $64, %rsp
    
    # Store arguments in stack slots
    mov     %rdi, 0(%rsp)       # nx
    mov     %rsi, 8(%rsp)       # ny
    mov     %rdx, 16(%rsp)      # nz
    mov     %rcx, 24(%rsp)      # iters
    mov     %r8, 32(%rsp)       # b
    mov     %r9, 40(%rsp)       # x
    mov     16(%rbp), %rax      # work (7th argument, after 6 registers + return addr)
    mov     %rax, 48(%rsp)
    
    # total = nx*ny*nz
    mov     0(%rsp), %rax
    imul    8(%rsp), %rax
    imul    16(%rsp), %rax
    mov     %rax, 56(%rsp)
    
    # Set up pointers
    mov     48(%rsp), %r8       # p = work
    mov     48(%rsp), %r9
    mov     56(%rsp), %rax
    shl     $3, %rax
    add     %rax, %r9           # q = work + total
    mov     48(%rsp), %r10
    shl     $4, %rax            # total * 8 * 2 = total * 16
    add     %rax, %r10          # r = work + 2*total
    mov     56(%rsp), %rax
    shl     $3, %rax
    sub     %rax, %r10          # adjust: r = work + 2*total actually means + 2*total*8 bytes
    
    # recompute r properly
    mov     48(%rsp), %r10      # work
    mov     56(%rsp), %rax
    shl     $4, %rax            # total * 16 = total*8*2
    add     %rax, %r10          # work + 2*total*8 = work + 2*total elements
    
    # --- compute A(x) into q ---
    mov     40(%rsp), %r15      # x pointer
    xor     %eax, %eax          # i
.Li:
    xor     %ecx, %ecx          # j
.Lj:
    xor     %edx, %edx          # k
.Lk:
    # index = (i*ny + j)*nz + k
    mov     %rax, %rsi
    imul    8(%rsp), %rsi       # i*ny
    add     %rcx, %rsi          # +j
    imul    16(%rsp), %rsi      # *nz
    add     %rdx, %rsi          # +k
    
    # 6*x[idx]
    movsd   (%r15,%rsi,8), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1        # 2x
    addsd   %xmm0, %xmm1        # 3x
    addsd   %xmm0, %xmm1        # 4x
    addsd   %xmm0, %xmm1        # 5x
    addsd   %xmm0, %xmm1        # 6x
    movsd   %xmm1, %xmm2
    
    # subtract left (i>0)
    test    %rax, %rax
    je      .skip_left
    mov     16(%rsp), %rdi
    imul    8(%rsp), %rdi       # ny*nz
    mov     %rsi, %r11
    sub     %rdi, %r11
    movsd   (%r15,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_left:
    
    # subtract right (i<nx-1)
    mov     0(%rsp), %rdi
    dec     %rdi
    cmp     %rax, %rdi
    jle     .skip_right
    mov     16(%rsp), %rdi
    imul    8(%rsp), %rdi       # ny*nz
    mov     %rsi, %r11
    add     %rdi, %r11
    movsd   (%r15,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_right:
    
    # subtract down (j>0)
    test    %rcx, %rcx
    je      .skip_down
    mov     %rsi, %r11
    mov     16(%rsp), %rdi
    sub     %rdi, %r11
    movsd   (%r15,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_down:
    
    # subtract up (j<ny-1)
    mov     8(%rsp), %rdi
    dec     %rdi
    cmp     %rcx, %rdi
    jle     .skip_up
    mov     %rsi, %r11
    mov     16(%rsp), %rdi
    add     %rdi, %r11
    movsd   (%r15,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_up:
    
    # subtract back (k>0)
    test    %rdx, %rdx
    je      .skip_back
    mov     %rsi, %r11
    dec     %r11
    movsd   (%r15,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_back:
    
    # subtract front (k<nz-1)
    mov     16(%rsp), %rdi
    dec     %rdi
    cmp     %rdx, %rdi
    jle     .skip_front
    mov     %rsi, %r11
    inc     %r11
    movsd   (%r15,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_front:
    
    # store q[idx]
    movsd   %xmm2, (%r9,%rsi,8)
    
    inc     %rdx
    mov     16(%rsp), %rdi
    cmp     %rdx, %rdi
    jg      .Lk
    inc     %rcx
    mov     8(%rsp), %rdi
    cmp     %rcx, %rdi
    jg      .Lj
    inc     %rax
    mov     0(%rsp), %rdi
    cmp     %rax, %rdi
    jg      .Li
    
    # --- r = b - q, rr = r.r ---
    pxor    %xmm7, %xmm7
    mov     56(%rsp), %rcx
    xor     %eax, %eax
.Lr_init:
    mov     32(%rsp), %rdi
    movsd   (%rdi,%rax,8), %xmm0
    movsd   (%r9,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10,%rax,8)
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm7
    inc     %rax
    cmp     %rcx, %rax
    jl      .Lr_init
    
    # --- p = r ---
    xor     %eax, %eax
.Lp_init:
    movsd   (%r10,%rax,8), %xmm0
    movsd   %xmm0, (%r8,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jl      .Lp_init
    
    # --- main iteration ---
    mov     24(%rsp), %rcx
    test    %rcx, %rcx
    jle     .Ldone
    
.Liter:
    # save iteration count
    mov     %rcx, %r14
    
    # --- q = A(p) ---
    xor     %eax, %eax
.Li2:
    xor     %ecx, %ecx
.Lj2:
    xor     %edx, %edx
.Lk2:
    mov     %rax, %rsi
    imul    8(%rsp), %rsi
    add     %rcx, %rsi
    imul    16(%rsp), %rsi
    add     %rdx, %rsi
    
    movsd   (%r8,%rsi,8), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, %xmm2
    
    test    %rax, %rax
    je      .skip_left2
    mov     16(%rsp), %rdi
    imul    8(%rsp), %rdi
    mov     %rsi, %r11
    sub     %rdi, %r11
    movsd   (%r8,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_left2:
    
    mov     0(%rsp), %rdi
    dec     %rdi
    cmp     %rax, %rdi
    jle     .skip_right2
    mov     16(%rsp), %rdi
    imul    8(%rsp), %rdi
    mov     %rsi, %r11
    add     %rdi, %r11
    movsd   (%r8,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_right2:
    
    test    %rcx, %rcx
    je      .skip_down2
    mov     %rsi, %r11
    mov     16(%rsp), %rdi
    sub     %rdi, %r11
    movsd   (%r8,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_down2:
    
    mov     8(%rsp), %rdi
    dec     %rdi
    cmp     %rcx, %rdi
    jle     .skip_up2
    mov     %rsi, %r11
    mov     16(%rsp), %rdi
    add     %rdi, %r11
    movsd   (%r8,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_up2:
    
    test    %rdx, %rdx
    je      .skip_back2
    mov     %rsi, %r11
    dec     %r11
    movsd   (%r8,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_back2:
    
    mov     16(%rsp), %rdi
    dec     %rdi
    cmp     %rdx, %rdi
    jle     .skip_front2
    mov     %rsi, %r11
    inc     %r11
    movsd   (%r8,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_front2:
    
    movsd   %xmm2, (%r9,%rsi,8)
    
    inc     %rdx
    mov     16(%rsp), %rdi
    cmp     %rdx, %rdi
    jg      .Lk2
    inc     %rcx
    mov     8(%rsp), %rdi
    cmp     %rcx, %rdi
    jg      .Lj2
    inc     %rax
    mov     0(%rsp), %rdi
    cmp     %rax, %rdi
    jg      .Li2
    
    # --- p.q ---
    pxor    %xmm6, %xmm6
    mov     56(%rsp), %rcx
    xor     %eax, %eax
.Ldot:
    movsd   (%r8,%rax,8), %xmm0
    movsd   (%r9,%rax,8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm6
    inc     %rax
    cmp     %rcx, %rax
    jl      .Ldot
    
    # alpha = rr / (p.q)
    movsd   %xmm7, %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, %xmm5
    
    # x += alpha*p
    xor     %eax, %eax
.Lx:
    mov     40(%rsp), %rdi
    movsd   (%rdi,%rax,8), %xmm1
    movsd   (%r8,%rax,8), %xmm2
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rdi,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jl      .Lx
    
    # r -= alpha*q
    xor     %eax, %eax
.Lr:
    movsd   (%r10,%rax,8), %xmm1
    movsd   (%r9,%rax,8), %xmm2
    mulsd   %xmm5, %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, (%r10,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jl      .Lr
    
    # rr_new = r.r
    pxor    %xmm4, %xmm4
    xor     %eax, %eax
.Lrr:
    movsd   (%r10,%rax,8), %xmm0
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm4
    inc     %rax
    cmp     %rcx, %rax
    jl      .Lrr
    
    # beta = rr_new / rr
    movsd   %xmm4, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, %xmm6
    
    # p = r + beta*p
    xor     %eax, %eax
.Lp:
    movsd   (%r10,%rax,8), %xmm1
    movsd   (%r8,%rax,8), %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r8,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jl      .Lp
    
    # rr = rr_new
    movsd   %xmm4, %xmm7
    
    dec     %r14
    mov     %r14, %rcx
    jnz     .Liter
    
.Ldone:
    # return rr in xmm0
    movsd   %xmm7, %xmm0
    
    # restore stack and callee-saved registers
    mov     %rbp, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size cg, .-cg
