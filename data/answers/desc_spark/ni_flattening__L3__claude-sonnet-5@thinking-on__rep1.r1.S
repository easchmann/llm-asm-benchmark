// ni_flattening: PPM-style flattening coefficient computation
// void ni_flattening(long n, const double *q, double *flat)
//
// Cell layout in q: 7 doubles per cell (density, vx, vy, vz, pressure,
// gamma, internal energy), cell index c stored starting at byte offset
// 56*(c+2) from q (c ranges from -2 to n+1).
//
// For cell i (0 <= i < n), with base = q + 56*i (bytes):
//   p(i-2) = base+32,  p(i-1) = base+88,  p(i) = base+144,
//   p(i+1) = base+200, p(i+2) = base+256
//   vx(i)  = base+120, vx(i+1) = base+176
//   gamma(i) = base+152
//
// d = |p(i+1)-p(i-1)|
// b = d / max(|p(i+2)-p(i-2)|, 1e-99)
// z = d / (gamma(i) * p(i))
// if vx(i+1) < vx(i):
//     A = clamp((0.85-b)*10, 0, 1)
//     B = min((0.75-z)*2, 1)
//     flat[i] = min(max(A,B), 1)
// else:
//     flat[i] = 1

    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
c_max_denom:
    .double 1e-99
c_0_85:
    .double 0.85
c_10:
    .double 10.0
c_0_75:
    .double 0.75
c_2:
    .double 2.0
c_0:
    .double 0.0
c_1:
    .double 1.0

    .text
    .globl ni_flattening
    .type ni_flattening,@function
ni_flattening:
    // rdi = n, rsi = q, rdx = flat
    xorq    %rcx, %rcx

    movapd  abs_mask(%rip), %xmm15      // abs mask (reused)
    movsd   c_max_denom(%rip), %xmm14   // 1e-99 (reused)
    movsd   c_1(%rip), %xmm13           // 1.0 (reused)
    movsd   c_0(%rip), %xmm12           // 0.0 (reused)

.Lloop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    imulq   $56, %rcx, %rax
    addq    %rsi, %rax                  // rax = base = q + 56*i

    movsd   176(%rax), %xmm5            // vx(i+1)
    movsd   120(%rax), %xmm6            // vx(i)
    comisd  %xmm6, %xmm5                // compare vx(i+1) vs vx(i)
    jb      .Lcompute

    movapd  %xmm13, %xmm9               // else flat[i] = 1.0
    jmp     .Lstore

.Lcompute:
    movsd   200(%rax), %xmm0            // p(i+1)
    movsd   88(%rax), %xmm1             // p(i-1)
    subsd   %xmm1, %xmm0                // p(i+1)-p(i-1)
    andpd   %xmm15, %xmm0               // d = |p(i+1)-p(i-1)|

    movsd   256(%rax), %xmm1            // p(i+2)
    movsd   32(%rax), %xmm2             // p(i-2)
    subsd   %xmm2, %xmm1                // p(i+2)-p(i-2)
    andpd   %xmm15, %xmm1               // |p(i+2)-p(i-2)|
    maxsd   %xmm14, %xmm1               // denom = max(., 1e-99)

    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2                // b = d/denom

    movsd   152(%rax), %xmm3            // gamma(i)
    mulsd   144(%rax), %xmm3            // gamma(i)*p(i)
    movsd   %xmm0, %xmm4
    divsd   %xmm3, %xmm4                // z = d/(gamma*p)

    movsd   c_0_85(%rip), %xmm7
    subsd   %xmm2, %xmm7                // 0.85-b
    mulsd   c_10(%rip), %xmm7           // (0.85-b)*10
    maxsd   %xmm12, %xmm7               // clamp lower 0
    minsd   %xmm13, %xmm7               // clamp upper 1  -> A

    movsd   c_0_75(%rip), %xmm8
    subsd   %xmm4, %xmm8                // 0.75-z
    mulsd   c_2(%rip), %xmm8            // (0.75-z)*2
    minsd   %xmm13, %xmm8               // cap at 1 -> B

    movapd  %xmm7, %xmm9
    maxsd   %xmm8, %xmm9                // max(A,B)
    minsd   %xmm13, %xmm9               // final cap at 1

.Lstore:
    movsd   %xmm9, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening
