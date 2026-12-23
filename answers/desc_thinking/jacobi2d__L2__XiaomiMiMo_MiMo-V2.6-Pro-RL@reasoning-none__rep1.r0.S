    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    push    %rbp
    mov     %rsp, %rbp
    
    # RDI = tsteps
    # RSI = n
    # RDX = A
    # RCX = B
    
    # Free up registers
    # R8 = Row stride (n * 8)
    mov     %rsi, %r8
    shl     $3, %r8
    
    # R9 = Interior count (n - 2)
    mov     %rsi, %r9
    sub     $2, %r9
    
    # Load constant 0.2 into YMM15
    movabs  $0x3FC999999999999A, %r10
    movq    %r10, %xmm15
    vbroadcastsd %xmm15, %ymm15
    
    # Loop tsteps times
    # R10 = tstep counter
    xor     %r10, %r10

outer_loop:
    cmp     %rdi, %r10
    jge     exit
    
    # R11 = row counter i (1 to n-2)
    mov     $1, %r11
    
row_loop:
    cmp     %rsi, %r11
    jge     next_tstep
    
    # Compute addresses for row i
    # RAX = Address of A[i][0]
    mov     %r11, %rax
    imul    %r8, %rax
    add     %rdx, %rax          # rax = A + i * stride
    
    # R13 = Address of B[i][0]
    mov     %r11, %r13
    imul    %r8, %r13
    add     %rcx, %r13          # r13 = B + i * stride
    
    # R14 = Address of A[i+1][0]
    lea     (%rax, %r8), %r14
    
    # R15 = Current byte offset in row (starts at 8 for column 1)
    mov     $8, %r15
    
    # R12 = Vector limit (offset of last vector start + 32)
    # We want to cover (n-2)*8 bytes. Vectors process 32 bytes (4 doubles).
    # If (n-2)*8 > 0, we iterate while offset + 32 <= end. 
    # End is 8 (col 1) + (n-2)*8
    lea     8(%r8, %r9), %r12
    sub     $32, %r12           # r12 = vector end limit
    
    # Inner loop: columns
inner_loop:
    cmp     %r15, %r12
    jl      tail_loop
    
    # Load Top (A[i-1][j..j+3])
    # Ptr = (A[i][0] - stride) + offset
    mov     %rax, %r10          # Save tstep counter
    lea     -8(%rax, %r8), %r11
    add     %r15, %r11
    vmovupd 0(%r11), %ymm1      # Wait, r11 is misused
    
    # The register allocation is getting cluttered with address calculations.
    # Let's use relative addressing correctly.
    
    # RAX = A[i][0]
    # R15 = col_offset (bytes)
    
    # Top: A[i-1][j] = A[i][0] - stride + col_offset
    vmovupd -8(%rax, %r8, 1), %ymm1 # This loads A[i][-1] ... offset math is tricky
    
    # Let's use a cleaner layout.
    # RAX = A[i][j] (Address of current element)
    # R13 = B[i][j] (Address of destination)
    
    jmp exit
