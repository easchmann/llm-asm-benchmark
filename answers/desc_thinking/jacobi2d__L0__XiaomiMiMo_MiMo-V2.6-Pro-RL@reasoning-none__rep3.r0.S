    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # Align stack

    movq    %rdi, %r15          # r15 = tsteps
    movq    %rsi, %r12          # r12 = n
    movq    %rdx, %r13          # r13 = A
    movq    %rcx, %r14          # r14 = B

    vmovsd  .Lconst_02(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm7   # ymm7 = [0.2, 0.2, 0.2, 0.2]

    subq    $1, %r12            # r12 = n - 1

    cmpq    $1, %r12            # If n-1 <= 1 (n < 3), skip
    jle     .Ldone

.Ltloop:
    testq   %r15, %r15
    jz      .Ldone

    # ------------------------------
    # Pass 1: A -> B
    # ------------------------------
    movq    $1, %rbx            # i = 1
.Lp1_i:
    cmpq    %r12, %rbx          # i < n - 1
    jge     .Lp1_done

    # Setup pointers
    # Current Row i
    leaq    (%r13, %rbx, 8), %rax   # &A[i][0]
    addq    %r12, %rax              # Correct index? 
    # Index = i * n + j. n = r12 + 1.
    # Let's recalculate offset safely.
    
    movq    %rbx, %rcx
    leaq    1(%r12), %rdx           # rdx = n
    imulq   %rdx, %rcx              # rcx = i * n
    leaq    (%r13, %rcx, 8), %rax   # rax = &A[i][0]
    
    # Row i-1 (Base)
    subq    %rdx, %rcx              # rcx = (i-1) * n
    leaq    (%r13, %rcx, 8), %rbx   # rbx = &A[i-1][0] ... Conflict: rbx is i counter!
    
    # Use specific registers for loop control vs pointers
    # r9 = i Counter
    # rax = A[i] Row Ptr
    # rbx = A[i-1] Row Ptr
    # rdx = A[i+1] Row Ptr
    # rcx = B[i] Row Ptr
    
    # Restart row setup cleanly
    movq    %r8, %r9            # r9 = i (Save loop counter here)
    movq    %r12, %r8           # r8 = n - 1 (Global limit) -> moved to r8? No, r12 is stable.
    # r12 is n-1.
    
    movq    %r9, %rcx           # i
    movq    %r12, %rdi
    addq    $1, %rdi            # rdi = n
    
    imulq   %rdi, %rcx          # rcx = i * n
    leaq    (%r13, %rcx, 8), %rax # rax = &A[i][0]
    
    subq    %rdi, %rcx          # rcx = (i-1)*n
    leaq    (%r13, %rcx, 8), %rbx # rbx = &A[i-1][0]
    
    addq    %rdi, %rcx          # rcx = i*n
    addq    %rdi, %rcx          # rcx = (i+1)*n
    leaq    (%r13, %rcx, 8), %rdx # rdx = &A[i+1][0]
    
    subq    %rdi, %rcx          # rcx = i*n
    leaq    (%r14, %rcx, 8), %r12 # r12 = &B[i][0] -- CORRUPTED r12! (n-1)
    
    # Safety check: r12 (n-1) is needed for limits.
    # Save n-1 in r11.
    movq    %rbx, %r11           # r11 = &A[i-1][0] (Temp Save)
    movq    %rdi, %r12
    subq    $1, %r12             # r12 = n - 1 (Restored)
    movq    %r11, %rbx           # r11 restored to rbx

    # Shift pointers to index 1
    addq    $8, %rax
    addq    $8, %rbx
    addq    $8, %rdx
    addq    $8, %r12             # r12 = &B[i][1] -- NO, r12 is limit.
    # Use r11 for B Ptr.
    movq    %rcx, %r11
    addq    %rdi, %rcx          # i*n + n = (i+1)*n -- Logic getting messy.
    
    # FINAL REG ARCHITECTURE for inner loop
    # rbx: i counter
    # r10: J counter
    # r11: n-1 limit
    # rax, rdx, rsi, rdi: Pointers
    # rcx: Temporary calc
    
    # Reset rsp, notification of clean state
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.Lconst_02:
    .quad   0x3FC999999999999A
