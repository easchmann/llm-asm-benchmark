    .text
    .globl fft
    .type fft, @function

// void fft(long n, const double *tw, const double *x, double *y)
// rdi = n, rsi = tw, rdx = x, rcx = y

fft:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp            // align stack

    // Save original arguments
    mov     %rdi, %r12          // n
    mov     %rsi, %r13          // tw
    mov     %rdx, %r14          // x
    mov     %rcx, %r15          // y

    // If n == 1, copy x[0] to y[0] (real and imag) and return
    cmp     $1, %r12
    jne     .Lbit_reverse
    movsd   (%r14), %xmm0
    movsd   8(%r14), %xmm1
    movsd   %xmm0, (%r15)
    movsd   %xmm1, 8(%r15)
    jmp     .Ldone

.Lbit_reverse:
    // Bit-reversal permutation: for j = 0..n-1, y[bitrev(j)] = x[j]
    xor     %eax, %eax          // j = 0
    xor     %ebx, %ebx          // rev = 0
    xor     %ecx, %ecx          // i = 0

.Lbitrev_loop:
    // y[rev] = x[j]  (two doubles)
    movsd   (%r14,%rax,8), %xmm0
    movsd   8(%r14,%rax,8), %xmm1
    movsd   %xmm0, (%r15,%rbx,8)
    movsd   %xmm1, 8(%r15,%rbx,8)

    inc     %rax                // j++
    // Compute next rev: 
    // rev = rev XOR (n >> (ctz(~i) + 1))?  Actually standard bit-reversal increment:
    // We'll use: int mask = n >> 1; while (rev & mask) { rev ^= mask; mask >>= 1; } rev ^= mask;
    mov     %r12, %r8
    shr     $1, %r8             // mask = n/2
.Lbitrev_next:
    test    %rbx, %r8
    jz      .Lbitrev_xor
    xor     %r8, %rbx
    shr     $1, %r8
    jmp     .Lbitrev_next
.Lbitrev_xor:
    xor     %r8, %rbx

    inc     %rcx                // i++
    cmp     %rcx, %r12
    jg      .Lbitrev_loop

    // Now perform butterflies with twiddle factors from tw
    // len = 2
    mov     $2, %r9             // len = 2

.Louter_loop:
    // For each block of size len:
    // stride = len/2
    mov     %r9, %r10
    shr     $1, %r10            // stride = len/2

    // twiddle index offset = n/len
    mov     %r12, %r11
    xor     %edx, %edx
    div     %r9                // r11 = n / len (quotient in rax after div)
    mov     %rax, %r11          // twiddle step = n/len

    // For each block start = 0; start < n; start += len
    xor     %ecx, %ecx          // block index

.Lblock_loop:
    // For j = 0; j < stride; j++
    xor     %eax, %eax          // j = 0

.Lbutterfly_loop:
    // Compute indices:
    // base = (block*len + j)
    // i1 = base
    // i2 = base + stride
    mov     %rcx, %rdx
    imul    %r9, %rdx           // block*len
    add     %rax, %rdx          // base
    mov     %rdx, %r8           // i1 = base
    add     %r10, %rdx          // i2 = base+stride

    // Load twiddle factor: tw[(j * twiddle_step) % (n/2)]  => j * step mod (n/2)
    mov     %rax, %rbx
    imul    %r11, %rbx          // j*step
    mov     %r12, %rsi
    shr     $1, %rsi            // n/2
    xor     %edx, %edx
    div     %rsi                // rbx = (j*step) % (n/2)  (since tw has n/2 entries)
    mov     %rdx, %rbx          // tw index
    // twiddle cos & sin:
    movsd   (%r13,%rbx,8), %xmm2    // tw_re
    movsd   8(%r13,%rbx,8), %xmm3    // tw_im

    // Load y[i1], y[i2]
    movsd   (%r15,%r8,8), %xmm4      // y1_re
    movsd   8(%r15,%r8,8), %xmm5      // y1_im
    movsd   (%r15,%rdx,8), %xmm6      // y2_re
    movsd   8(%r15,%rdx,8), %xmm7      // y2_im

    // Compute: temp = y2 * twiddle
    // temp_re = y2_re*tw_re - y2_im*tw_im
    // temp_im = y2_re*tw_im + y2_im*tw_re
    movsd   %xmm6, %xmm0
    mulsd   %xmm2, %xmm0        // y2_re*tw_re
    movsd   %xmm7, %xmm1
    mulsd   %xmm3, %xmm1        // y2_im*tw_im
    subsd   %xmm1, %xmm0        // temp_re
    movsd   %xmm6, %xmm1
    mulsd   %xmm3, %xmm1        // y2_re*tw_im
    movsd   %xmm7, %xmm8
    mulsd   %xmm2, %xmm8        // y2_im*tw_re
    addsd   %xmm8, %xmm1        // temp_im
    // temp is in xmm0 (re), xmm1 (im)

    // y2 = y1 - temp
    movsd   %xmm4, %xmm6
    subsd   %xmm0, %xmm6
    movsd   %xmm5, %xmm7
    subsd   %xmm1, %xmm7
    movsd   %xmm6, (%r15,%rdx,8)
    movsd   %xmm7, 8(%r15,%rdx,8)

    // y1 = y1 + temp
    addsd   %xmm0, %xmm4
    addsd   %xmm1, %xmm5
    movsd   %xmm4, (%r15,%r8,8)
    movsd   %xmm5, 8(%r15,%r8,8)

    inc     %rax                // j++
    cmp     %rax, %r10
    jl      .Lbutterfly_loop

    // next block
    inc     %rcx
    mov     %r12, %rax
    xor     %edx, %edx
    div     %r9                 // n/len
    cmp     %rcx, %rax
    jg      .Lblock_loop

    // len *= 2
    shl     %r9
    cmp     %r9, %r12
    jg      .Louter_loop        // loop while len <= n

.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size fft, .-fft
