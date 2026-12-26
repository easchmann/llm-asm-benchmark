.text
.globl jacobi2d
.type jacobi2d, @function
.align 32

jacobi2d:
    # void jacobi2d(long tsteps, long n, double *A, double *B)
    # RDI = tsteps, RSI = n, RDX = A, RCX = B
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15         # r15 = tsteps
    movq %rsi, %r14         # r14 = n
    movq %rdx, %r12         # r12 = A
    movq %rcx, %r13         # r13 = B

    testq %r15, %r15
    jle .Lend

    movq %r14, %rax
    imulq $8, %rax          # row_stride = n * 8
    movq %rax, %rbp         # rbp = row_stride (bytes)

    vbroadcastsd .LC0(%rip), %ymm15   # ymm15 = 0.2

.Ltstep_loop:
    # --- B = stencil(A) ---
    movq %r12, %rax           # rax = A_cur (row i-1)
    leaq (%r12,%rbp), %rdx    # rdx = A_mid (row i)
    leaq (%rdx,%rbp), %rsi    # rsi = A_nxt (row i+1)
    movq %r13, %rdi           # rdi = B_dst (row i)
    movq $1, %rbx             # i = 1

.Lrow_loop_B:
    # r14 = n
    # interior columns are 1 .. n-2 (inclusive), count = n-2
    leaq -2(%r14), %r8        # r8 = n-2 (trip count for vector loop)
    testq %r8, %r8
    jle .Lnext_row_B          # n < 3, but n>=3 guaranteed, so usually not taken

    # Setup vector pointers: first interior element at offset 8 (index 1)
    leaq 8(%rax), %r10        # A_cur + 1
    leaq 8(%rdx), %r11        # A_mid + 1
    leaq 8(%rsi), %rcx        # A_nxt + 1
    leaq 8(%rdi), %r9         # B_dst + 1

.Lcol_loop_B:
    # Load center 4 elements of current row
    vmovupd (%r11), %ymm0
    # Add above (row i-1)
    vaddpd (%r10), %ymm0, %ymm0
    # Add below (row i+1)
    vaddpd (%rcx), %ymm0, %ymm0
    # Add left (shift right by 64 bits = 1 element)
    vperm2f128 $0x11, %ymm0, %ymm0, %ymm1   # low128 <- high128, high128 <- high128
    vpermilpd $0x0e, %ymm0, %ymm2           # swap pairs within 128-bit lanes
    # ymm1 has elements [3,2,3,2] in low lane? Let's use standard shifts
    # Better: vpermpd for left/right within 128-bit lanes
    # Left neighbor: element j-1. For vector [j,j+1,j+2,j+3], left is [j-1,j,j+1,j+2]
    # vpermpd $0b01001110 (0x4e) rotates right by 1 within each 128-bit lane.
    vpermpd $0x4e, %ymm0, %ymm1   # right neighbor? No, 0x4e = 01 00 11 10 -> src[1],src[0],src[3],src[2]. This is swap pairs.
    # Right rotate by 1 within lane: indices [3,0,1,2] -> mask 0b11_00_01_10 = 0xE4? 
    # vpermpd: dst[i] = src[mask[i]]
    # Want dst[0]=src[3](left), dst[1]=src[0], dst[2]=src[1], dst[3]=src[2] for right shift (left neighbor).
    # Mask = 3,0,1,2 = 0b11_00_01_10 = 0xE4 (low lane), same for high lane -> 0xEE? No, immediate is 8-bit for 4 elements.
    # vpermpd $0xE4, %ymm0, %ymm1 -> left neighbor (shift right)
    vpermpd $0xE4, %ymm0, %ymm1   # left neighbor
    vaddpd %ymm1, %ymm0, %ymm0
    # Right neighbor: shift left within lane. dst[0]=src[1], dst[1]=src[2], dst[2]=src[3], dst[3]=src[0] (from next lane? no, boundary)
    # Mask = 1,2,3,0 = 0b01_10_11_00 = 0x6C
    vpermpd $0x6C, %ymm0, %ymm1   # right neighbor
    vaddpd %ymm1, %ymm0, %ymm0

    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)

    addq $32, %r10
    addq $32, %r11
    addq $32, %rcx
    addq $32, %r9
    subq $4, %r8
    jg .Lcol_loop_B

.Lnext_row_B:
    addq %rbp, %rax
    addq %rbp, %rdx
    addq %rbp, %rsi
    addq %rbp, %rdi
    incq %rbx
    cmpq %r14, %rbx
    jl .Lrow_loop_B

    # --- A = stencil(B) ---
    movq %r13, %rax           # rax = B_cur
    leaq (%r13,%rbp), %rdx    # rdx = B_mid
    leaq (%rdx,%rbp), %rsi    # rsi = B_nxt
    movq %r12, %rdi           # rdi = A_dst
    movq $1, %rbx             # i = 1

.Lrow_loop_A:
    leaq -2(%r14), %r8        # r8 = n-2
    testq %r8, %r8
    jle .Lnext_row_A

    leaq 8(%rax), %r10
    leaq 8(%rdx), %r11
    leaq 8(%rsi), %rcx
    leaq 8(%rdi), %r9

.Lcol_loop_A:
    vmovupd (%r11), %ymm0
    vaddpd (%r10), %ymm0, %ymm0
    vaddpd (%rcx), %ymm0, %ymm0
    vpermpd $0xE4, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vpermpd $0x6C, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)

    addq $32, %r10
    addq $32, %r11
    addq $32, %rcx
    addq $32, %r9
    subq $4, %r8
    jg .Lcol_loop_A

.Lnext_row_A:
    addq %rbp, %rax
    addq %rbp, %rdx
    addq %rbp, %rsi
    addq %rbp, %rdi
    incq %rbx
    cmpq %r14, %rbx
    jl .Lrow_loop_A

    decq %r15
    jne .Ltstep_loop

.Lend:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 32
.LC0:
    .double 0.2

.section .text
.size jacobi2d, .-jacobi2d
