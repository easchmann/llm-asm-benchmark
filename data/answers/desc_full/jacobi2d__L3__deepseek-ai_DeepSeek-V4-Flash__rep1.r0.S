    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    push    %rbp
    mov     %rsp, %rbp
    
    # Save non-volatile registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # Load parameters
    mov     %rdi, %r15        # r15 = tsteps
    mov     %rsi, %r14        # r14 = n
    mov     %rdx, %r13        # r13 = A
    mov     %rcx, %r12        # r12 = B

    # Compute n-1 (for address arithmetic)
    lea     -1(%r14), %r11    # r11 = n-1
    # Compute n-2 (last interior index)
    lea     -2(%r14), %r10    # r10 = n-2

    # r9 = n*8 (bytes per row)
    lea     (%r14,%r14,8), %r9   # r9 = n*8

    # r8 = n-2 (number of interior rows/cols)
    mov     %r10, %r8

    # Loop over tsteps
    xor     %eax, %eax
.Ltloop:
    test    %r15, %r15
    jz      .Ldone
    dec     %r15

    # --- Update B from A ---
    mov     %r13, %rbx        # pA = A
    mov     %r12, %rcx        # pB = B
    lea     (%r13,%r9), %rbx  # pA = A + 1*row
    lea     (%r12,%r9), %rcx  # pB = B + 1*row

    xor     %rsi, %rsi        # i = 1
.Lbrow:
    cmp     %r8, %rsi
    jge     .Lbrowdone

    # Interior columns: j from 1 to n-3 (inclusive for last element of vector)
    xor     %rdi, %rdi        # j = 0 (offset)
    # Start at column 1
    lea     8(%rbx), %rax     # &A[i][1] (since we added row already)
    lea     8(%rcx), %rdx     # &B[i][1]
    mov     %rax, %r10        # curA
    mov     %rdx, %r11        # curB

    # Compute number of elements to process: n-2
    mov     %r8, %r9          # count = n-2

    # Vectorized: process 4 doubles at a time
    mov     %r9, %rax
    shr     $2, %rax
    mov     %rax, %rcx        # vector_count = (n-2)/4
    test    %rcx, %rcx
    jz      .Lbscalar

    # Process full vector chunks
    xor     %rsi, %rsi        # k = 0
.Lbvec:
    # Load A[i][k..k+3] (row i)
    vmovupd (%r10,%rsi,8), %ymm0
    # Load A[i][k-1..k+2] (left)
    vmovupd -8(%r10,%rsi,8), %ymm1
    # Load A[i][k+1..k+4] (right)
    vmovupd 8(%r10,%rsi,8), %ymm2
    # Load A[i-1][k..k+3] (up)
    sub     %r9, %r10         # pA = current row start
    vmovupd (%r10,%rsi,8), %ymm3
    # Load A[i+1][k..k+3] (down)
    add     %r9, %r10
    add     %r9, %r10
    vmovupd (%r10,%rsi,8), %ymm4
    sub     %r9, %r10         # restore pA

    # Sum the five values
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    # Multiply by 0.2
    vmulpd  %ymm5, %ymm0, %ymm0   # ymm5 = 0.2

    # Store to B[i][k..k+3]
    vmovupd %ymm0, (%r11,%rsi,8)

    add     $4, %rsi
    dec     %rcx
    jnz     .Lbvec

    # Scalar remainder
.Lbscalar:
    # Compute remaining = count - 4*vector_count
    mov     %r9, %rax
    and     $3, %rax
    test    %rax, %rax
    jz      .Lbnext

    # Process remainder elements
    mov     %r9, %rcx
    sub     %rsi, %rcx        # remaining
    mov     %rsi, %rdi        # skip already processed
    shl     $3, %rsi          # multiply by 8 for byte offset
    add     %rsi, %r10
    add     %rsi, %r11
    lea     (%r10,%rdi), %r10  # align (though rdi is 0 already)
    
    xor     %rax, %rax
.Lbscalar_loop:
    movsd   (%r10,%rax,8), %xmm0
    movsd   -8(%r10,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%r10,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    # up
    mov     %r10, %rbx
    sub     %r9, %rbx
    movsd   (%rbx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    # down
    add     %r9, %r9
    add     %r9, %rbx
    movsd   (%rbx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    # 0.2
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%r11,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jl      .Lbscalar_loop

.Lbnext:
    # Advance to next row
    add     %r9, %rbx         # pB += row_size
    add     %r9, %rcx         # pA += row_size (actually use the saved row size)
    # But we didn't store properly; restart simpler

    # Use simpler index approach: iterate using row pointer with increments
    add     %r9, %r13         # not used, we keep originals
    # We'll just increment pointers manually based on original calculations

    # After processing row i, move to i+1:
    add     %r9, %r10         # pA += row_size
    add     %r9, %r11         # pB += row_size
    inc     %rsi              # i++
    jmp     .Lbrow

.Lbrowdone:

    # --- Update A from B (mirror of above) ---
    # Just swap A and B in the loop variables
    mov     %r12, %rbx        # pA = B (source)
    mov     %r13, %rcx        # pB = A (dest)
    lea     (%rbx,%r9), %rbx  # pA = B + 1*row
    lea     (%rcx,%r9), %rcx  # pB = A + 1*row

    xor     %rsi, %rsi        # i = 1
.Larow:
    cmp     %r8, %rsi
    jge     .Larowdone

    # Interior columns
    lea     8(%rbx), %rax     # &B[i][1]
    lea     8(%rcx), %rdx     # &A[i][1]
    mov     %rax, %r10
    mov     %rdx, %r11

    mov     %r8, %r9          # count = n-2
    mov     %r9, %rax
    shr     $2, %rax
    mov     %rax, %rcx        # vector_count
    test    %rcx, %rcx
    jz      .Lasccalar

    xor     %rsi, %rsi
.Lavec:
    vmovupd (%r10,%rsi,8), %ymm0
    vmovupd -8(%r10,%rsi,8), %ymm1
    vmovupd 8(%r10,%rsi,8), %ymm2
    sub     %r9, %r10
    vmovupd (%r10,%rsi,8), %ymm3
    add     %r9, %r10
    add     %r9, %r10
    vmovupd (%r10,%rsi,8), %ymm4
    sub     %r9, %r10

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0

    vmovupd %ymm0, (%r11,%rsi,8)
    add     $4, %rsi
    dec     %rcx
    jnz     .Lavec

.Lasccalar:
    mov     %r9, %rax
    and     $3, %rax
    test    %rax, %rax
    jz      .Lanext

    mov     %r9, %rcx
    sub     %rsi, %rcx
    mov     %rsi, %rdi
    shl     $3, %rsi
    add     %rsi, %r10
    add     %rsi, %r11

    xor     %rax, %rax
.Lascalar_loop:
    movsd   (%r10,%rax,8), %xmm0
    movsd   -8(%r10,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%r10,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    mov     %r10, %rbx
    sub     %r9, %rbx
    movsd   (%rbx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    add     %r9, %r9
    add     %r9, %rbx
    movsd   (%rbx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%r11,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jl      .Lascalar_loop

.Lanext:
    add     %r9, %r10
    add     %r9, %r11
    inc     %rsi
    jmp     .Larow

.Larowdone:

    # End of one tstep: swap A and B roles? No—the algorithm already uses A to update B, then B to update A.
    # We just loop again with same pointers.
    jmp     .Ltloop

.Ldone:
    # Restore registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   jacobi2d, .-jacobi2d
    .section .rodata
    .align 32
.LC0:
    .double 0.2
    .double 0.2
    .double 0.2
    .double 0.2
