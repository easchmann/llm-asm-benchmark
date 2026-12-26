        .text
        .globl jacobi1d
        .type jacobi1d, @function
jacobi1d:
        // Arguments:
        // %rdi = tsteps
        // %rsi = n
        // %rdx = A
        // %rcx = B

        // Interior loop goes from i = 1 to i = n-2
        // Loop condition: i < n-1
        lea     -1(%rsi), %r8          // limit = n-1
        
        // Set up constant 1/3
        vmovsd  .Lone_third(%rip), %xmm0
        vbroadcastsd %xmm0, %ymm0
        
.Ltsteps_loop:
        mov     $1, %r9                // i = 1
        
        // --- Pass 1: Update B from A ---
.Lpass1_vec:
        // Check if i + 4 <= n-1
        lea     4(%r9), %r10
        cmp     %r8, %r10
        jg      .Lpass1_scalar // scalar tail
        
        vmovupd -8(%rdx, %r9, 8), %ymm1  // A[i-1] .. A[i+2]
        vmovupd (%rdx, %r9, 8), %ymm2    // A[i]   .. A[i+3]
        vmovupd 8(%rdx, %r9, 8), %ymm3   // A[i+1] .. A[i+4]
        
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        
        vmovupd %ymm1, (%rcx, %r9, 8)   // Store to B[i] .. B[i+3]
        
        add     $4, %r9
        jmp     .Lpass1_vec
        
.Lpass1_scalar:
        cmp     %r8, %r9
        jge     .Lpass2_start
        
        movsd   -8(%rdx, %r9, 8), %xmm1
        addsd   (%rdx, %r9, 8), %xmm1
        addsd   8(%rdx, %r9, 8), %xmm1
        mulsd   %xmm0, %xmm1
        
        movsd   %xmm1, (%rcx, %r9, 8)
        inc     %r9
        jmp     .Lpass1_scalar

.Lpass2_start:
        mov     $1, %r9
        
        // --- Pass 2: Update A from B ---
.Lpass2_vec:
        lea     4(%r9), %r10
        cmp     %r8, %r10
        jg      .Lpass2_scalar
        
        vmovupd -8(%rcx, %r9, 8), %ymm1
        vmovupd (%rcx, %r9, 8), %ymm2
        vmovupd 8(%rcx, %r9, 8), %ymm3
        
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        
        vmovupd %ymm1, (%rdx, %r9, 8)
        
        add     $4, %r9
        jmp     .Lpass2_vec
        
.Lpass2_scalar:
        cmp     %r8, %r9
        jge     .Lpass2_end
        
        movsd   -8(%rcx, %r9, 8), %xmm1
        addsd   (%rcx, %r9, 8), %xmm1
        addsd   8(%rcx, %r9, 8), %xmm1
        mulsd   %xmm0, %xmm1
        
        movsd   %xmm1, (%rdx, %r9, 8)
        inc     %r9
        jmp     .Lpass2_scalar

.Lpass2_end:
        dec     %rdi           // decrement tsteps
        jnz     .Ltsteps_loop
        
        vzeroupper
        ret

        .section .rodata
        .align 32
.Lone_third:
        .double 0.3333333333333333
