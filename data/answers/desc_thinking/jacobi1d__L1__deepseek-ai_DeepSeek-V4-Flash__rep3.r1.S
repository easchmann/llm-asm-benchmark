    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # Save arguments
    mov     %rdi, %r12          # tsteps
    mov     %rsi, %r13          # n
    mov     %rdx, %r14          # A
    mov     %rcx, %r15          # B
    
    # Compute n-2 (number of inner elements)
    sub     $2, %r13            # r13 = n-2
    
    # Preload 1/3 multiplier for vector operations
    movsd   .Lthreeds(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm3  # ymm3 = [1/3 repeated]  -- actually not directly, fix below
    # Better: load 1/3 into all lanes:
    movq    .Lone_thirds(%rip), %xmm0
    vpbroadcastq %xmm0, %ymm3   # ymm3 = 1/3 in each double

    # Main loop over tsteps
.Ltloop:
    mov     %r13, %r10          #  i_count = n-2
    
    # First loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    xor     %rax, %rax          # i = 0 (relative)
    cmp     $8, %r13
    jl      .Lskip_vec_B
    
.LBloop_vec:
    # Load A[i-1..i+6], A[i..i+7], A[i+1..i+8]
    vmovupd (%r14,%rax,8), %ymm0    # A[i..i+7]
    vmovupd 8(%r14,%rax,8), %ymm1   # A[i+1..i+8]
    vmovupd -8(%r14,%rax,8), %ymm2  # A[i-1..i+6]
    
    vaddpd  %ymm1, %ymm0, %ymm0    # A[i]+A[i+1..]
    vaddpd  %ymm2, %ymm0, %ymm0    # A[i-1]+A[i]+A[i+1]
    
    vmulpd  %ymm3, %ymm0, %ymm0    # / 3
    
    vmovupd %ymm0, (%r15,%rax,8)   # store to B[i..i+7]
    
    add     $8, %rax
    cmp     %r13, %rax
    jle     .LBloop_vec
    
    sub     $8, %rax
.LBloop_tail:
    cmp     %rax, %r13
    je      .Ldone_B
    # Scalar element
    lea     -8(%r14,%rax,8), %rcx   # A[i-1]
    lea     (%r14,%rax,8), %rdx     # A[i]
    lea     8(%r14,%rax,8), %rsi    # A[i+1]
    movsd   (%rcx), %xmm0
    addsd   (%rdx), %xmm0
    addsd   (%rsi), %xmm0
    divsd   .Lthreeds(%rip), %xmm0
    movsd   %xmm0, (%r15,%rax,8)
    add     $1, %rax
    jmp     .LBloop_tail
.Ldone_B:
    jmp     .Lafter_B
.Lskip_vec_B:
    # scalar only for B
.LB_scalar_only:
    xor     %rax, %rax
.LB_s:
    cmp     %r13, %rax
    je      .Ldone_B_s
    lea     -8(%r14,%rax,8), %rcx
    lea     (%r14,%rax,8), %rdx
    lea     8(%r14,%rax,8), %rsi
    movsd   (%rcx), %xmm0
    addsd   (%rdx), %xmm0
    addsd   (%rsi), %xmm0
    divsd   .Lthreeds(%rip), %xmm0
    movsd   %xmm0, (%r15,%rax,8)
    inc     %rax
    jmp     .LB_s
.Ldone_B_s:
.Lafter_B:
    
    # Second loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    xor     %rax, %rax
    cmp     $8, %r13
    jl      .Lskip_vec_A
    
.LAloop_vec:
    vmovupd (%r15,%rax,8), %ymm0    # B[i..i+7]
    vmovupd 8(%r15,%rax,8), %ymm1   # B[i+1..i+8]
    vmovupd -8(%r15,%rax,8), %ymm2  # B[i-1..i+6]
    
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    
    vmulpd  %ymm3, %ymm0, %ymm0
    
    vmovupd %ymm0, (%r14,%rax,8)   # store to A[i..i+7]
    
    add     $8, %rax
    cmp     %r13, %rax
    jle     .LAloop_vec
    
    sub     $8, %rax
.LAloop_tail:
    cmp     %rax, %r13
    je      .Ldone_A
    lea     -8(%r15,%rax,8), %rcx   # B[i-1]
    lea     (%r15,%rax,8), %rdx     # B[i]
    lea     8(%r15,%rax,8), %rsi    # B[i+1]
    movsd   (%rcx), %xmm0
    addsd   (%rdx), %xmm0
    addsd   (%rsi), %xmm0
    divsd   .Lthreeds(%rip), %xmm0
    movsd   %xmm0, (%r14,%rax,8)
    add     $1, %rax
    jmp     .LAloop_tail
.Ldone_A:
    jmp     .Lafter_A
.Lskip_vec_A:
    # scalar only for A
    xor     %rax, %rax
.LA_s:
    cmp     %r13, %rax
    je      .Ldone_A_s
    lea     -8(%r15,%rax,8), %rcx
    lea     (%r15,%rax,8), %rdx
    lea     8(%r15,%rax,8), %rsi
    movsd   (%rcx), %xmm0
    addsd   (%rdx), %xmm0
    addsd   (%rsi), %xmm0
    divsd   .Lthreeds(%rip), %xmm0
    movsd   %xmm0, (%r14,%rax,8)
    inc     %rax
    jmp     .LA_s
.Ldone_A_s:
.Lafter_A:
    
    dec     %r12
    jnz     .Ltloop
    
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
.Lthreeds:
    .double 3.0
.Lone_thirds:
    .quad 0x3FD5555555555555   # 1/3 as double

    .size   jacobi1d, .-jacobi1d
