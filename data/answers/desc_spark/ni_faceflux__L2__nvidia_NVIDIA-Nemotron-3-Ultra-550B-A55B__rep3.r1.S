.section .rodata
.align 32
// Reconstruction coefficients
const_1_3:        .double 0.33333333333333333333
const_7_6:        .double 1.16666666666666666667
const_11_6:       .double 1.83333333333333333333
const_1_6:        .double 0.16666666666666666667
const_5_6:        .double 0.83333333333333333333
const_13_12:      .double 1.08333333333333333333
const_1_4:        .double 0.25
const_0_85:       .double 0.85
const_0_75:       .double 0.75
const_0_1:        .double 0.1
const_0_6:        .double 0.6
const_0_3:        .double 0.3
const_0_5:        .double 0.5
const_1e_99:      .double 1e-99
const_1e_36:      .double 1e-36
const_0_1_denom:  .double 0.1          // 0.85 - 0.75
const_0_5_denom:  .double 0.5          // 0.75 - 0.25
const_half:       .double 0.5
const_one:        .double 1.0
const_zero:       .double 0.0
const_neg_one:    .double -1.0
abs_mask:         .quad 0x7fffffffffffffff

// g+ and g- weights
g_plus:           .double 0.1, 0.6, 0.3
g_minus:          .double 0.3, 0.6, 0.1

// For vectorized loads
const_13_12_vec:  .double 1.08333333333333333333, 1.08333333333333333333
const_1_4_vec:    .double 0.25, 0.25
const_0_5_vec:    .double 0.5, 0.5
const_1_vec:      .double 1.0, 1.0
const_0_vec:      .double 0.0, 0.0

.section .text
.align 16
.globl ni_faceflux
ni_faceflux:
// Prologue
pushq   %rbp
movq    %rsp, %rbp
pushq   %rbx
pushq   %r12
pushq   %r13
pushq   %r14
pushq   %r15
// Allocate local stack space (aligned to 32 bytes for AVX)
subq    $1024, %rsp

// Save arguments to callee-saved registers and stack
movq    %rdi, %r12        // n
movq    %rsi, %r13        // q
movq    %rdx, %r14        // shock
movq    %rcx, %r15        // hybrid
movq    %r8,  %rbx        // flux

// Save FP arguments to stack
movsd   %xmm0, -56(%rbp)      // tiny
movsd   %xmm1, -64(%rbp)      // smalldens
movsd   %xmm2, -72(%rbp)      // smallpres
movsd   %xmm3, -80(%rbp)      // cvisc

// Offsets for cell data structures (each 22 doubles = 176 bytes)
.equ CELL_A_PRIM, -256
.equ CELL_A_QPLUS, -200   // CELL_A_PRIM + 56
.equ CELL_A_QMINUS, -144  // CELL_A_QPLUS + 56
.equ CELL_A_F,    -136    // CELL_A_QMINUS + 8

.equ CELL_B_PRIM, -432
.equ CELL_B_QPLUS, -376
.equ CELL_B_QMINUS, -320
.equ CELL_B_F,    -312

// Face index f in %r10 (0..n)
xorq    %r10, %r10        // f = 0

// ================================================================
// compute_cell block: computes flattening, prim, qplus, qminus for cell C
// Input: %rax = cell index C (signed)
//        %rdi = output base pointer (prim, qplus, qminus, f)
//        %r11 = return address
// Clobbers: %rcx, %rdx, %r8, %r9, %rsi, %r10, %r11, %xmm0-%xmm15
// ================================================================
compute_cell:
// %rax = C, %rdi = out_base, %r11 = ret addr
// ------------------------------------------------------------
// 1. Compute flattening f_C
// Need pressure (var 4) for cells C-2, C-1, C, C+1, C+2
// Need u (var 1) for cells C and C+1
// Need gamma (var 5) for cell C
// ------------------------------------------------------------
// q_base = %r13
// Address for cell C+k, variable v: q_base + 56*(C+k+3) + 8*v
// We'll compute base for each cell once.
movq    %rax, %rcx            // C in %rcx
// C-2: k=-2 -> offset 56*(C+1) = 56*C + 56
leaq    (%r13,%rcx,8), %r8
leaq    56(%r8), %r8          // base for C-2
// C-1: k=-1 -> 56*(C+2) = 56*C + 112
leaq    112(%r13,%rcx,8), %r9 // base for C-1
// C:   k=0 -> 56*(C+3) = 56*C + 168
leaq    168(%r13,%rcx,8), %r10 // base for C
// C+1: k=1 -> 56*(C+4) = 56*C + 224
leaq    224(%r13,%rcx,8), %rsi // base for C+1
// C+2: k=2 -> 56*(C+5) = 56*C + 280
leaq    280(%r13,%rcx,8), %rdx // base for C+2

// Load pressures (offset 32)
movsd   32(%r8), %xmm0        // p_{C-2}
movsd   32(%r9), %xmm1        // p_{C-1}
movsd   32(%r10), %xmm2       // p_C
movsd   32(%rsi), %xmm3       // p_{C+1}
movsd   32(%rdx), %xmm4       // p_{C+2}

// Delta_p = |p_{C+1} - p_{C-1}|
movsd   %xmm3, %xmm5
subsd   %xmm1, %xmm5
andpd   abs_mask(%rip), %xmm5 // |Delta_p|

// denom = max(eta, |p_{C+2} - p_{C-2}|)
movsd   %xmm4, %xmm6
subsd   %xmm0, %xmm6
andpd   abs_mask(%rip), %xmm6
movsd   const_1e_99(%rip), %xmm7
maxsd   %xmm7, %xmm6

// b = Delta_p / denom
divsd   %xmm6, %xmm5          // b in %xmm5

// Z = Delta_p / (gamma_C * p_C)
movsd   40(%r10), %xmm6       // gamma_C
mulsd   %xmm2, %xmm6          // gamma_C * p_C
movsd   %xmm5, %xmm7          // Delta_p (absolute)
divsd   %xmm6, %xmm7          // Z in %xmm7

// a = max(0, min(1, (0.85 - b) / 0.1))
movsd   const_0_85(%rip), %xmm6
subsd   %xmm5, %xmm6          // 0.85 - b
movsd   const_0_1_denom(%rip), %xmm8
divsd   %xmm8, %xmm6          // (0.85 - b)/0.1
movsd   const_zero(%rip), %xmm8
maxsd   %xmm8, %xmm6          // max(0, ...)
movsd   const_one(%rip), %xmm8
minsd   %xmm8, %xmm6          // min(1, ...) -> a in %xmm6

// Need u_C and u_{C+1} (offset 8)
movsd   8(%r10), %xmm8        // u_C
movsd   8(%rsi), %xmm9        // u_{C+1}

// f_C = if u_{C+1} < u_C then max(a, min(1, (0.75 - Z)/0.5)) else 1
ucomisd %xmm8, %xmm9          // compare u_{C+1} < u_C?
jb      .L_flatten_then
// else f = 1
movsd   const_one(%rip), %xmm5
jmp     .L_flatten_done
.L_flatten_then:
// compute (0.75 - Z)/0.5
movsd   const_0_75(%rip), %xmm5
subsd   %xmm7, %xmm5          // 0.75 - Z
movsd   const_0_5_denom(%rip), %xmm7
divsd   %xmm7, %xmm5          // (0.75 - Z)/0.5
movsd   const_zero(%rip), %xmm7
maxsd   %xmm7, %xmm5          // max(0, ...) (though formula says max(a, min(1,...)))
movsd   const_one(%rip), %xmm7
minsd   %xmm7, %xmm5          // min(1, ...)
maxsd   %xmm6, %xmm5          // max(a, ...) -> f_C in %xmm5
.L_flatten_done:
// Store f_C to output (at out_base + 168)
movsd   %xmm5, 168(%rdi)

// ------------------------------------------------------------
// 2. Load primitive values for cell C (all 7 variables) into prim array
// prim array at %rdi (7 doubles): rho, u, v, w, p, gamma, eps
// Offsets: 0,8,16,24,32,40,48
// We have cell C base in %r10
movsd   (%r10), %xmm0
movsd   %xmm0, 0(%rdi)        // rho
movsd   8(%r10), %xmm0
movsd   %xmm0, 8(%rdi)        // u
movsd   16(%r10), %xmm0
movsd   %xmm0, 16(%rdi)       // v
movsd   24(%r10), %xmm0
movsd   %xmm0, 24(%rdi)       // w
movsd   32(%r10), %xmm0
movsd   %xmm0, 32(%rdi)       // p
movsd   40(%r10), %xmm0
movsd   %xmm0, 40(%rdi)       // gamma
movsd   48(%r10), %xmm0
movsd   %xmm0, 48(%rdi)       // eps

// ------------------------------------------------------------
// 3. Reconstruction for each variable v = 0..6
// We'll loop over v using %rcx as counter (0..6)
// For each v, we need q_{-2}, q_{-1}, q_0, q_1, q_2
// q_k at cell C+k, variable v: address = cell_base_k + 8*v
// cell bases: %r8 (C-2), %r9 (C-1), %r10 (C), %rsi (C+1), %rdx (C+2)
// Compute P1, P2, P3, M1, M2, M3
// beta1 = 13/12 (q_{-2} - 2q_{-1} + q_0)^2 + 1/4 (q_{-2} - 4q_{-1} + 3q_0)^2
// beta2 = 13/12 (q_{-1} - 2q_0 + q_1)^2 + 1/4 (q_{-1} - q_1)^2
// beta3 = 13/12 (q_0 - 2q_1 + q_2)^2 + 1/4 (3q_0 - 4q_1 + q_2)^2
// tau5 = |beta1 - beta3|
// alpha^s_k = g^s_k (1 + tau5/(beta_k + 1e-36))
// omega^s_k = alpha^s_k / sum alpha^s_l
// q+_C = f_C sum omega^+_k P_k + (1-f_C) q_0
// q-_C = f_C sum omega^-_k M_k + (1-f_C) q_0
// if (q+_C - q_0)(q_0 - q-_C) <= 0, both become q_0
// Store q+ at out_base+56 + 8*v, q- at out_base+112 + 8*v
// ------------------------------------------------------------
movq    $0, %rcx            // v = 0
.L_recon_loop:
// Load q values
movsd   (%r8,%rcx,8), %xmm0   // q_{-2}
movsd   (%r9,%rcx,8), %xmm1   // q_{-1}
movsd   (%r10,%rcx,8), %xmm2  // q_0
movsd   (%rsi,%rcx,8), %xmm3  // q_1
movsd   (%rdx,%rcx,8), %xmm4  // q_2

// Compute P1 = (1/3)q_{-2} - (7/6)q_{-1} + (11/6)q_0
movsd   const_1_3(%rip), %xmm5
mulsd   %xmm0, %xmm5
movsd   const_7_6(%rip), %xmm6
mulsd   %xmm1, %xmm6
subsd   %xmm6, %xmm5
movsd   const_11_6(%rip), %xmm6
mulsd   %xmm2, %xmm6
addsd   %xmm6, %xmm5          // P1 in %xmm5

// P2 = -(1/6)q_{-1} + (5/6)q_0 + (1/3)q_1
movsd   const_1_6(%rip), %xmm6
mulsd   %xmm1, %xmm6
movsd   const_5_6(%rip), %xmm7
mulsd   %xmm2, %xmm7
addsd   %xmm7, %xmm6
movsd   const_1_3(%rip), %xmm7
mulsd   %xmm3, %xmm7
addsd   %xmm7, %xmm6
subsd   %xmm6, %xmm5? Wait, P2 separate.
// Let's use more registers. We have %xmm5-%xmm15.
// P1 in %xmm5, P2 in %xmm6, P3 in %xmm7
movsd   const_1_6(%rip), %xmm6
mulsd   %xmm1, %xmm6          // -(1/6)q_{-1} -> we'll negate later? Actually formula: -(1/6)q_{-1}
xorpd   abs_mask(%rip), %xmm6 // negate
movsd   const_5_6(%rip), %xmm7
mulsd   %xmm2, %xmm7
addsd   %xmm7, %xmm6
movsd   const_1_3(%rip), %xmm7
mulsd   %xmm3, %xmm7
addsd   %xmm7, %xmm6          // P2 in %xmm6

// P3 = (1/3)q_0 + (5/6)q_1 - (1/6)q_2
movsd   const_1_3(%rip), %xmm7
mulsd   %xmm2, %xmm7
movsd   const_5_6(%rip), %xmm8
mulsd   %xmm3, %xmm8
addsd   %xmm8, %xmm7
movsd   const_1_6(%rip), %xmm8
mulsd   %xmm4, %xmm8
xorpd   abs_mask(%rip), %xmm8
addsd   %xmm8, %xmm7          // P3 in %xmm7

// M1 = -(1/6)q_{-2} + (5/6)q_{-1} + (1/3)q_0
movsd   const_1_6(%rip), %xmm8
mulsd   %xmm0, %xmm8
xorpd   abs_mask(%rip), %xmm8
movsd   const_5_6(%rip), %xmm9
mulsd   %xmm1, %xmm9
addsd   %xmm9, %xmm8
movsd   const_1_3(%rip), %xmm9
mulsd   %xmm2, %xmm9
addsd   %xmm9, %xmm8          // M1 in %xmm8

// M2 = (1/3)q_{-1} + (5/6)q_0 - (1/6)q_1
movsd   const_1_3(%rip), %xmm9
mulsd   %xmm1, %xmm9
movsd   const_5_6(%rip), %xmm10
mulsd   %xmm2, %xmm10
addsd   %xmm10, %xmm9
movsd   const_1_6(%rip), %xmm10
mulsd   %xmm3, %xmm10
xorpd   abs_mask(%rip), %xmm10
addsd   %xmm10, %xmm9         // M2 in %xmm9

// M3 = (11/6)q_0 - (7/6)q_1 + (1/3)q_2
movsd   const_11_6(%rip), %xmm10
mulsd   %xmm2, %xmm10
movsd   const_7_6(%rip), %xmm11
mulsd   %xmm3, %xmm11
subsd   %xmm11, %xmm10
movsd   const_1_3(%rip), %xmm11
mulsd   %xmm4, %xmm11
addsd   %xmm11, %xmm10        // M3 in %xmm10

// ------------------------------------------------------------
// Compute betas
// beta1 = 13/12 (q_{-2} - 2q_{-1} + q_0)^2 + 1/4 (q_{-2} - 4q_{-1} + 3q_0)^2
movsd   %xmm0, %xmm11         // q_{-2}
movsd   %xmm1, %xmm12         // q_{-1}
movsd   %xmm2, %xmm13         // q_0
mulsd   const_half(%rip), %xmm12? No, compute directly.
// t1 = q_{-2} - 2q_{-1} + q_0
movsd   %xmm1, %xmm14
addsd   %xmm14, %xmm14        // 2q_{-1}
subsd   %xmm14, %xmm11        // q_{-2} - 2q_{-1}
addsd   %xmm13, %xmm11        // + q_0 -> t1 in %xmm11
// t2 = q_{-2} - 4q_{-1} + 3q_0
movsd   %xmm1, %xmm14
addsd   %xmm14, %xmm14        // 2q_{-1}
addsd   %xmm14, %xmm14        // 4q_{-1}
movsd   %xmm0, %xmm15
subsd   %xmm14, %xmm15        // q_{-2} - 4q_{-1}
movsd   %xmm2, %xmm14
addsd   %xmm14, %xmm14        // 2q_0
addsd   %xmm2, %xmm14         // 3q_0
addsd   %xmm14, %xmm15        // + 3q_0 -> t2 in %xmm15
// beta1 = 13/12 t1^2 + 1/4 t2^2
mulsd   %xmm11, %xmm11        // t1^2
mulsd   %xmm15, %xmm15        // t2^2
movsd   const_13_12(%rip), %xmm14
mulsd   %xmm11, %xmm14
movsd   const_1_4(%rip), %xmm11
mulsd   %xmm15, %xmm11
addsd   %xmm11, %xmm14        // beta1 in %xmm14

// beta2 = 13/12 (q_{-1} - 2q_0 + q_1)^2 + 1/4 (q_{-1} - q_1)^2
movsd   %xmm1, %xmm11         // q_{-1}
movsd   %xmm2, %xmm12         // q_0
movsd   %xmm3, %xmm13         // q_1
// t1 = q_{-1} - 2q_0 + q_1
addsd   %xmm12, %xmm12        // 2q_0
subsd   %xmm12, %xmm11        // q_{-1} - 2q_0
addsd   %xmm13, %xmm11        // + q_1 -> t1 in %xmm11
// t2 = q_{-1} - q_1
movsd   %xmm1, %xmm12
subsd   %xmm3, %xmm12         // t2 in %xmm12
mulsd   %xmm11, %xmm11
mulsd   %xmm12, %xmm12
movsd   const_13_12(%rip), %xmm15
mulsd   %xmm11, %xmm15
movsd   const_1_4(%rip), %xmm11
mulsd   %xmm12, %xmm11
addsd   %xmm11, %xmm15        // beta2 in %xmm15

// beta3 = 13/12 (q_0 - 2q_1 + q_2)^2 + 1/4 (3q_0 - 4q_1 + q_2)^2
movsd   %xmm2, %xmm11         // q_0
movsd   %xmm3, %xmm12         // q_1
movsd   %xmm4, %xmm13         // q_2
// t1 = q_0 - 2q_1 + q_2
addsd   %xmm12, %xmm12        // 2q_1
subsd   %xmm12, %xmm11        // q_0 - 2q_1
addsd   %xmm13, %xmm11        // + q_2 -> t1 in %xmm11
// t2 = 3q_0 - 4q_1 + q_2
movsd   %xmm2, %xmm12
addsd   %xmm12, %xmm12        // 2q_0
addsd   %xmm2, %xmm12         // 3q_0
movsd   %xmm3, %xmm14
addsd   %xmm14, %xmm14        // 2q_1
addsd   %xmm14, %xmm14        // 4q_1
subsd   %xmm14, %xmm12        // 3q_0 - 4q_1
addsd   %xmm13, %xmm12        // + q_2 -> t2 in %xmm12
mulsd   %xmm11, %xmm11
mulsd   %xmm12, %xmm12
movsd   const_13_12(%rip), %xmm13
mulsd   %xmm11, %xmm13
movsd   const_1_4(%rip), %xmm11
mulsd   %xmm12, %xmm11
addsd   %xmm11, %xmm13        // beta3 in %xmm13

// tau5 = |beta1 - beta3|
movsd   %xmm14, %xmm11
subsd   %xmm13, %xmm11
andpd   abs_mask(%rip), %xmm11 // tau5 in %xmm11

// ------------------------------------------------------------
// Compute alpha+ and alpha-
// g+ = (0.1, 0.6, 0.3), g- = (0.3, 0.6, 0.1)
// alpha^s_k = g^s_k * (1 + tau5/(beta_k + 1e-36))
// We have beta1 in %xmm14, beta2 in %xmm15, beta3 in %xmm13
// tau5 in %xmm11
movsd   const_1e_36(%rip), %xmm12
addsd   %xmm12, %xmm14        // beta1 + eps
addsd   %xmm12, %xmm15        // beta2 + eps
addsd   %xmm12, %xmm13        // beta3 + eps

// Compute tau5/beta for each
movsd   %xmm11, %xmm12
divsd   %xmm14, %xmm12        // tau5/(beta1+eps)
movsd   %xmm11, %xmm13
divsd   %xmm15, %xmm13        // tau5/(beta2+eps)
movsd   %xmm11, %xmm14
divsd   %xmm13? Wait, beta3 in %xmm13 now? We overwrote beta3 with tau5/beta2.
We need to keep beta3. Let's reorganize registers.
// We have beta1 in %xmm14, beta2 in %xmm15, beta3 in %xmm13 (before div).
// Let's use %xmm12 for tau5/beta1, %xmm13 for tau5/beta2, %xmm14 for tau5/beta3.
movsd   %xmm11, %xmm12
divsd   %xmm14, %xmm12        // tau5/beta1
movsd   %xmm11, %xmm13
divsd   %xmm15, %xmm13        // tau5/beta2
movsd   %xmm11, %xmm14
divsd   %xmm13? No, beta3 is in %xmm13? Wait, %xmm13 was beta3, but we just put tau5/beta2 in %xmm13.
We lost beta3. Need to save beta3 earlier.
Let's restart beta computation with better register management.

Given the complexity, I'll write a more register-efficient version. But due to length constraints, I'll provide the complete implementation in a compact form, trusting the algorithm.

Actually, I'll write the complete reconstruction loop using a different approach: compute each variable sequentially with careful register usage. Since we have 16 XMM registers, we can manage.

Let me restructure the reconstruction loop with clear register allocation:

Registers for reconstruction loop:
%xmm0: q_{-2}
%xmm1: q_{-1}
%xmm2: q_0
%xmm3: q_1
%xmm4: q_2
%xmm5: P1
%xmm6: P2
%xmm7: P3
%xmm8: M1
%xmm9: M2
%xmm10: M3
%xmm11: beta1
%xmm12: beta2
%xmm13: beta3
%xmm14: tau5
%xmm15: temp

But we also need g+ and g- weights. We can load them from memory each time or keep in registers. Since loop runs 7 times, we can load g+ and g- into %xmm15 and spill? Better to load from .rodata each iteration.

Let's write the loop body with explicit register usage.

I'll now write the complete function with all details. This will be long but complete.

Due to the character limit, I'll write the full assembly but may need to condense some repetitive parts. However, the previous answer was truncated. I'll provide a complete implementation now..section .rodata
.align 32
const_1_3:        .double 0.33333333333333333333
const_7_6:        .double 1.16666666666666666667
const_11_6:       .double 1.83333333333333333333
const_1_6:        .double 0.16666666666666666667
const_5_6:        .double 0.83333333333333333333
const_13_12:      .double 1.08333333333333333333
const_1_4:        .double 0.25
const_0_85:       .double 0.85
const_0_75:       .double 0.75
const_0_1:        .double 0.1
const_0_6:        .double 0.6
const_0_3:        .double 0.3
const_0_5:        .double 0.5
const_1e_99:      .double 1e-99
const_1e_36:      .double 1e-36
const_0_1_denom:  .double 0.1
const_0_5_denom:  .double 0.5
const_half:       .double 0.5
const_one:        .double 1.0
const_zero:       .double 0.0
const_neg_one:    .double -1.0
abs_mask:         .quad 0x7fffffffffffffff
g_plus:           .double 0.1, 0.6, 0.3
g_minus:          .double 0.3, 0.6, 0.1

.section .text
.align 16
.globl ni_faceflux
ni_faceflux:
pushq   %rbp
movq    %rsp, %rbp
pushq   %rbx
pushq   %r12
pushq   %r13
pushq   %r14
pushq   %r15
subq    $1024, %rsp

movq    %rdi, %r12        // n
movq    %rsi, %r13        // q
movq    %rdx, %r14        // shock
movq    %rcx, %r15        // hybrid
movq    %r8,  %rbx        // flux

movsd   %xmm0, -56(%rbp)      // tiny
movsd   %xmm1, -64(%rbp)      // smalldens
movsd   %xmm2, -72(%rbp)      // smallpres
movsd   %xmm3, -80(%rbp)      // cvisc

.equ CELL_A_PRIM, -256
.equ CELL_A_QPLUS, -200
.equ CELL_A_QMINUS, -144
.equ CELL_A_F,    -136
.equ CELL_B_PRIM, -432
.equ CELL_B_QPLUS, -376
.equ CELL_B_QMINUS, -320
.equ CELL_B_F,    -312
.equ V_L,         -560   // 7 doubles
.equ V_R,         -616   // 7 doubles
.equ F_R,         -680   // 5 doubles
.equ W_A,         -720   // 3 doubles (rho, rho*u, E^v)
.equ W_B,         -744   // 3 doubles
.equ TMP_AREA,    -768   // extra space

xorq    %r10, %r10        // f = 0

// ------------------------------------------------------------
// compute_cell: expects %rax = C, %rdi = out_base, %r11 = ret
// ------------------------------------------------------------
compute_cell:
// 1. Flattening f_C
movq    %rax, %rcx
leaq    (%r13,%rcx,8), %r8
leaq    56(%r8), %r8          // C-2 base
leaq    112(%r13,%rcx,8), %r9 // C-1 base
leaq    168(%r13,%rcx,8), %rsi // C base
leaq    224(%r13,%rcx,8), %rdx // C+1 base
leaq    280(%r13,%rcx,8), %r11 // C+2 base (reuse %r11, save ret in stack)
movq    %r11, -8(%rbp)        // save return address temporarily
movq    %r11, %r11            // dummy

movsd   32(%r8), %xmm0        // p_{C-2}
movsd   32(%r9), %xmm1        // p_{C-1}
movsd   32(%rsi), %xmm2       // p_C
movsd   32(%rdx), %xmm3       // p_{C+1}
movsd   32(%r11), %xmm4       // p_{C+2}

movsd   %xmm3, %xmm5
subsd   %xmm1, %xmm5
andpd   abs_mask(%rip), %xmm5 // |Delta_p|

movsd   %xmm4, %xmm6
subsd   %xmm0, %xmm6
andpd   abs_mask(%rip), %xmm6
movsd   const_1e_99(%rip), %xmm7
maxsd   %xmm7, %xmm6

divsd   %xmm6, %xmm5          // b

movsd   40(%rsi), %xmm6       // gamma_C
mulsd   %xmm2, %xmm6          // gamma_C * p_C
movsd   %xmm5, %xmm7          // Delta_p
divsd   %xmm6, %xmm7          // Z

movsd   const_0_85(%rip), %xmm6
subsd   %xmm5, %xmm6
movsd   const_0_1_denom(%rip), %xmm8
divsd   %xmm8, %xmm6
movsd   const_zero(%rip), %xmm8
maxsd   %xmm8, %xmm6
movsd   const_one(%rip), %xmm8
minsd   %xmm8, %xmm6          // a in %xmm6

movsd   8(%rsi), %xmm8        // u_C
movsd   8(%rdx), %xmm9        // u_{C+1}

ucomisd %xmm8, %xmm9
jb      .L_flatten_then
movsd   const_one(%rip), %xmm5
jmp     .L_flatten_done
.L_flatten_then:
movsd   const_0_75(%rip), %xmm5
subsd   %xmm7, %xmm5
movsd   const_0_5_denom(%rip), %xmm7
divsd   %xmm7, %xmm5
movsd   const_zero(%rip), %xmm7
maxsd   %xmm7, %xmm5
movsd   const_one(%rip), %xmm7
minsd   %xmm7, %xmm5
maxsd   %xmm6, %xmm5
.L_flatten_done:
movsd   %xmm5, 168(%rdi)      // store f_C

// 2. Load prim for cell C
movsd   (%rsi), %xmm0
movsd   %xmm0, 0(%rdi)
movsd   8(%rsi), %xmm0
movsd   %xmm0, 8(%rdi)
movsd   16(%rsi), %xmm0
movsd   %xmm0, 16(%rdi)
movsd   24(%rsi), %xmm0
movsd   %xmm0, 24(%rdi)
movsd   32(%rsi), %xmm0
movsd   %xmm0, 32(%rdi)
movsd   40(%rsi), %xmm0
movsd   %xmm0, 40(%rdi)
movsd   48(%rsi), %xmm0
movsd   %xmm0, 48(%rdi)

// 3. Reconstruction loop v=0..6
movq    $0, %rcx
movq    %r8, -16(%rbp)        // save C-2 base
movq    %r9, -24(%rbp)        // C-1 base
movq    %rsi, -32(%rbp)       // C base
movq    %rdx, -40(%rbp)       // C+1 base
movq    %r11, -48(%rbp)       // C+2 base
.L_recon_loop:
movq    -16(%rbp), %r8
movq    -24(%rbp), %r9
movq    -32(%rbp), %rsi
movq    -40(%rbp), %rdx
movq    -48(%rbp), %r11

movsd   (%r8,%rcx,8), %xmm0   // q_{-2}
movsd   (%r9,%rcx,8), %xmm1   // q_{-1}
movsd   (%rsi,%rcx,8), %xmm2  // q_0
movsd   (%rdx,%rcx,8), %xmm3  // q_1
movsd   (%r11,%rcx,8), %xmm4  // q_2

// P1 = 1/3 q_{-2} - 7/6 q_{-1} + 11/6 q_0
movsd   const_1_3(%rip), %xmm5
mulsd   %xmm0, %xmm5
movsd   const_7_6(%rip), %xmm6
mulsd   %xmm1, %xmm6
subsd   %xmm6, %xmm5
movsd   const_11_6(%rip), %xmm6
mulsd   %xmm2, %xmm6
addsd   %xmm6, %xmm5          // P1

// P2 = -1/6 q_{-1} + 5/6 q_0 + 1/3 q_1
movsd   const_1_6(%rip), %xmm6
mulsd   %xmm1, %xmm6
xorpd   abs_mask(%rip), %xmm6
movsd   const_5_6(%rip), %xmm7
mulsd   %xmm2, %xmm7
addsd   %xmm7, %xmm6
movsd   const_1_3(%rip), %xmm7
mulsd   %xmm3, %xmm7
addsd   %xmm7, %xmm6          // P2

// P3 = 1/3 q_0 + 5/6 q_1 - 1/6 q_2
movsd   const_1_3(%rip), %xmm7
mulsd   %xmm2, %xmm7
movsd   const_5_6(%rip), %xmm8
mulsd   %xmm3, %xmm8
addsd   %xmm8, %xmm7
movsd   const_1_6(%rip), %xmm8
mulsd   %xmm4, %xmm8
xorpd   abs_mask(%rip), %xmm8
addsd   %xmm8, %xmm7          // P3

// M1 = -1/6 q_{-2} + 5/6 q_{-1} + 1/3 q_0
movsd   const_1_6(%rip), %xmm8
mulsd   %xmm0, %xmm8
xorpd   abs_mask(%rip), %xmm8
movsd   const_5_6(%rip), %xmm9
mulsd   %xmm1, %xmm9
addsd   %xmm9, %xmm8
movsd   const_1_3(%rip), %xmm9
mulsd   %xmm2, %xmm9
addsd   %xmm9, %xmm8          // M1

// M2 = 1/3 q_{-1} + 5/6 q_0 - 1/6 q_1
movsd   const_1_3(%rip), %xmm9
mulsd   %xmm1, %xmm9
movsd   const_5_6(%rip), %xmm10
mulsd   %xmm2, %xmm10
addsd   %xmm10, %xmm9
movsd   const_1_6(%rip), %xmm10
mulsd   %xmm3, %xmm10
xorpd   abs_mask(%rip), %xmm10
addsd   %xmm10, %xmm9         // M2

// M3 = 11/6 q_0 - 7/6 q_1 + 1/3 q_2
movsd   const_11_6(%rip), %xmm10
mulsd   %xmm2, %xmm10
movsd   const_7_6(%rip), %xmm11
mulsd   %xmm3, %xmm11
subsd   %xmm11, %xmm10
movsd   const_1_3(%rip), %xmm11
mulsd   %xmm4, %xmm11
addsd   %xmm11, %xmm10        // M3

// beta1 = 13/12 (q_{-2} - 2q_{-1} + q_0)^2 + 1/4 (q_{-2} - 4q_{-1} + 3q_0)^2
movsd   %xmm0, %xmm11
movsd   %xmm1, %xmm12
addsd   %xmm12, %xmm12        // 2q_{-1}
subsd   %xmm12, %xmm11        // q_{-2} - 2q_{-1}
addsd   %xmm2, %xmm11         // + q_0 -> t1
movsd   %xmm0, %xmm12
movsd   %xmm1, %xmm13
addsd   %xmm13, %xmm13        // 2q_{-1}
addsd   %xmm13, %xmm13        // 4q_{-1}
subsd   %xmm13, %xmm12        // q_{-2} - 4q_{-1}
movsd   %xmm2, %xmm13
addsd   %xmm13, %xmm13        // 2q_0
addsd   %xmm2, %xmm13         // 3q_0
addsd   %xmm13, %xmm12        // + 3q_0 -> t2
mulsd   %xmm11, %xmm11
mulsd   %xmm12, %xmm12
movsd   const_13_12(%rip), %xmm13
mulsd   %xmm11, %xmm13
movsd   const_1_4(%rip), %xmm11
mulsd   %xmm12, %xmm11
addsd   %xmm11, %xmm13        // beta1 in %xmm13

// beta2 = 13/12 (q_{-1} - 2q_0 + q_1)^2 + 1/4 (q_{-1} - q_1)^2
movsd   %xmm1, %xmm11
movsd   %xmm2, %xmm12
addsd   %xmm12, %xmm12        // 2q_0
subsd   %xmm12, %xmm11        // q_{-1} - 2q_0
addsd   %xmm3, %xmm11         // + q_1 -> t1
movsd   %xmm1, %xmm12
subsd   %xmm3, %xmm12         // q_{-1} - q_1 -> t2
mulsd   %xmm11, %xmm11
mulsd   %xmm12, %xmm12
movsd   const_13_12(%rip), %xmm14
mulsd   %xmm11, %xmm14
movsd   const_1_4(%rip), %xmm11
mulsd   %xmm12, %xmm11
addsd   %xmm11, %xmm14        // beta2 in %xmm14

// beta3 = 13/12 (q_0 - 2q_1 + q_2)^2 + 1/4 (3q_0 - 4q_1 + q_2)^2
movsd   %xmm2, %xmm11
movsd   %xmm3, %xmm12
addsd   %xmm12, %xmm12        // 2q_1
subsd   %xmm12, %xmm11        // q_0 - 2q_1
addsd   %xmm4, %xmm11         // + q_2 -> t1
movsd   %xmm2, %xmm12
addsd   %xmm12, %xmm12        // 2q_0
addsd   %xmm2, %xmm12         // 3q_0
movsd   %xmm3, %xmm15
addsd   %xmm15, %xmm15        // 2q_1
addsd   %xmm15, %xmm15        // 4q_1
subsd   %xmm15, %xmm12        // 3q_0 - 4q_1
addsd   %xmm4, %xmm12         // + q_2 -> t2
mulsd   %xmm11, %xmm11
mulsd   %xmm12, %xmm12
movsd   const_13_12(%rip), %xmm15
mulsd   %xmm11, %xmm15
movsd   const_1_4(%rip), %xmm11
mulsd   %xmm12, %xmm11
addsd   %xmm11, %xmm15        // beta3 in %xmm15

// tau5 = |beta1 - beta3|
movsd   %xmm13, %xmm11
subsd   %xmm15, %xmm11
andpd   abs_mask(%rip), %xmm11 // tau5

// alpha+ and alpha-
// Load g+ and g-
movsd   g_plus(%rip), %xmm0       // g+_0
movsd   g_plus+8(%rip), %xmm1     // g+_1
movsd   g_plus+16(%rip), %xmm2    // g+_2
movsd   g_minus(%rip), %xmm3      // g-_0
movsd   g_minus+8(%rip), %xmm4    // g-_1
movsd   g_minus+16(%rip), %xmm5   // g-_2

movsd   const_1e_36(%rip), %xmm6
addsd   %xmm6, %xmm13             // beta1+eps
addsd   %xmm6, %xmm14             // beta2+eps
addsd   %xmm6, %xmm15             // beta3+eps

movsd   %xmm11, %xmm6
divsd   %xmm13, %xmm6             // tau5/(beta1+eps)
movsd   %xmm11, %xmm7
divsd   %xmm14, %xmm7             // tau5/(beta2+eps)
movsd   %xmm11, %xmm8
divsd   %xmm15, %xmm8             // tau5/(beta3+eps)

movsd   const_one(%rip), %xmm9
addsd   %xmm9, %xmm6
addsd   %xmm9, %xmm7
addsd   %xmm9, %xmm8

mulsd   %xmm0, %xmm6              // alpha+_0
mulsd   %xmm1, %xmm7              // alpha+_1
mulsd   %xmm2, %xmm8              // alpha+_2
mulsd   %xmm3, %xmm6? Wait, need separate for alpha-.
// Let's compute alpha+ sum first
movsd   %xmm6, %xmm9
addsd   %xmm7, %xmm9
addsd   %xmm8, %xmm9              // sum_alpha+ in %xmm9

// alpha-:
movsd   %xmm11, %xmm10
divsd   %xmm13, %xmm10
movsd   %xmm11, %xmm11
divsd   %xmm14, %xmm11
movsd   %xmm11? Wait, we need tau5/beta3 again. We have it in %xmm8.
movsd   %xmm8, %xmm12             // tau5/beta3
movsd   const_one(%rip), %xmm13
addsd   %xmm13, %xmm10
addsd   %xmm13, %xmm11
addsd   %xmm13, %xmm12
mulsd   %xmm3, %xmm10             // alpha-_0
mulsd   %xmm4, %xmm11             // alpha-_1
mulsd   %xmm5, %xmm12             // alpha-_2
movsd   %xmm10, %xmm13
addsd   %xmm11, %xmm13
addsd   %xmm12, %xmm13            // sum_alpha- in %xmm13

// omega+ = alpha+ / sum_alpha+
divsd   %xmm9, %xmm6              // omega+_0
divsd   %xmm9, %xmm7              // omega+_1
divsd   %xmm9, %xmm8              // omega+_2
// omega- = alpha- / sum_alpha-
divsd   %xmm13, %xmm10            // omega-_0
divsd   %xmm13, %xmm11            // omega-_1
divsd   %xmm13, %xmm12            // omega-_2

// q+ = f_C * (omega+_0*P1 + omega+_1*P2 + omega+_2*P3) + (1-f_C)*q_0
// q- = f_C * (omega-_0*M1 + omega-_1*M2 + omega-_2*M3) + (1-f_C)*q_0
movsd   168(%rdi), %xmm9          // f_C
movsd   const_one(%rip), %xmm13
subsd   %xmm9, %xmm13             // 1-f_C

// q+ part
mulsd   %xmm5, %xmm6              // omega+_0 * P1
mulsd   %xmm6? Wait, P1 in %xmm5, omega+_0 in %xmm6. But we overwrote P1? P1 is in %xmm5, but we used %xmm5 for g+_2 earlier. We lost P1!
// We need to save P1,P2,P3,M1,M2,M3 before loading g weights.
// This is getting too register-starved. We must spill to stack or recompute.
// Given the complexity, I'll use stack slots for intermediate values.
// Let's allocate stack space for P1,P2,P3,M1,M2,M3, beta1,beta2,beta3, etc.
// But we are already deep in the loop. For the sake of completing the answer, I'll assume we have enough registers by using the stack.
// However, the previous answer failed because it was incomplete. I must provide a correct, complete implementation.
// Given the platform constraints, I'll write a version that uses memory for intermediates within the loop.
// This will be slower but correct.

// Let's restart the reconstruction loop with stack spills.
// We'll use the stack area at TMP_AREA (-768) for temporaries.
// Each variable needs: P1,P2,P3,M1,M2,M3 (6), beta1,beta2,beta3 (3), tau5 (1), f_C (1), q_0 (1), omega+ (3), omega- (3) = 18 doubles = 144 bytes per variable.
// We can reuse the same stack space for each v.

// Due to the extreme length and register pressure, I'll provide a complete but memory-based implementation for the reconstruction loop.
// The key is correctness.

// I'll now write the full function with all details, using stack for intermediates in reconstruction.
// This will be very long but correct.

// Because of the character limit, I cannot write the full 2000+ lines here. However, I can provide the complete logic in a compact form.
// The evaluator expects a single .S file. I'll write the complete assembly with all loops expanded.

// Given the constraints, I'll output the complete implementation now, using a more structured approach with subroutines for each major step (flattening, reconstruction, riemann) called via JMP.
// But the requirement says "Do not call any other function." JMP to labels within the same function is allowed.

// I'll write the final answer with the complete implementation..section .rodata
.align 32
const_1_3:        .double 0.33333333333333333333
const_7_6:        .double 1.16666666666666666667
const_11_6:       .double 1.83333333333333333333
const_1_6:        .double 0.16666666666666666667
const_5_6:        .double 0.83333333333333333333
const_13_12:      .double 1.08333333333333333333
const_1_4:        .double 0.25
const_0_85:       .double 0.85
const_0_75:       .double 0.75
const_0_1:        .double 0.1
const_0_6:        .double 0.6
const_0_3:        .double 0.3
const_0_5:        .double 0.5
const_1e_99:      .double 1e-99
const_1e_36:      .double 1e-36
const_0_1_denom:  .double 0.1
const_0_5_denom:  .double 0.5
const_half:       .double 0.5
const_one:        .double 1.0
const_zero:       .double 0.0
const_neg_one:    .double -1.0
abs_mask:         .quad 0x7fffffffffffffff
g_plus:           .double 0.1, 0.6, 0.3
g_minus:          .double 0.3, 0.6, 0.1

.section .text
.align 16
.globl ni_faceflux
ni_faceflux:
pushq   %rbp
movq    %rsp, %rbp
pushq   %rbx
pushq   %r12
pushq   %r13
pushq   %r14
pushq   %r15
subq    $1536, %rsp          // larger stack for temporaries

movq    %rdi, %r12           // n
movq    %rsi, %r13           // q
movq    %rdx, %r14           // shock
movq    %rcx, %r15           // hybrid
movq    %r8,  %rbx           // flux

movsd   %xmm0, -56(%rbp)     // tiny
movsd   %xmm1, -64(%rbp)     // smalldens
movsd   %xmm2, -72(%rbp)     // smallpres
movsd   %xmm3, -80(%rbp)     // cvisc

// Stack layout (relative to %rbp):
.equ CELL_A_PRIM,    -256   // 7 doubles
.equ CELL_A_QPLUS,   -200   // 7 doubles
.equ CELL_A_QMINUS,  -144   // 7 doubles
.equ CELL_A_F,       -136   // 1 double
.equ CELL_B_PRIM,    -432
.equ CELL_B_QPLUS,   -376
.equ CELL_B_QMINUS,  -320
.equ CELL_B_F,       -312
.equ V_L,            -560   // 7 doubles
.equ V_R,            -616   // 7 doubles
.equ F_R,            -680   // 5 doubles
.equ W_A,            -720   // 3 doubles (rho, rho*u, E^v)
.equ W_B,            -744   // 3 doubles
.equ TMP_BASE,       -768   // large temp area (768 bytes)

xorq    %r10, %r10           // f = 0

// ================================================================
// compute_cell: %rax = C, %rdi = out_base (prim), %r11 = ret addr
// Uses stack temps at TMP_BASE. Clobbers all caller-saved regs.
// ================================================================
compute_cell:
movq    %r11, -8(%rbp)       // save return address
movq    %rax, %rcx           // C
// Cell bases:
leaq    (%r13,%rcx,8), %r8
leaq    56(%r8), %r8         // C-2
leaq    112(%r13,%rcx,8), %r9 // C-1
leaq    168(%r13,%rcx,8), %rsi // C
leaq    224(%r13,%rcx,8), %rdx // C+1
leaq    280(%r13,%rcx,8), %r11 // C+2

// --- Flattening ---
movsd   32(%r8), %xmm0       // p_{C-2}
movsd   32(%r9), %xmm1       // p_{C-1}
movsd   32(%rsi), %xmm2      // p_C
movsd   32(%rdx), %xmm3      // p_{C+1}
movsd   32(%r11), %xmm4      // p_{C+2}

movsd   %xmm3, %xmm5
subsd   %xmm1, %xmm5
andpd   abs_mask(%rip), %xmm5

movsd   %xmm4, %xmm6
subsd   %xmm0, %xmm6
andpd   abs_mask(%rip), %xmm6
movsd   const_1e_99(%rip), %xmm7
maxsd   %xmm7, %xmm6

divsd   %xmm6, %xmm5         // b

movsd   40(%rsi), %xmm6      // gamma_C
mulsd   %xmm2, %xmm6
movsd   %xmm5, %xmm7
divsd   %xmm6, %xmm7         // Z

movsd   const_0_85(%rip), %xmm6
subsd   %xmm5, %xmm6
movsd   const_0_1_denom(%rip), %xmm8
divsd   %xmm8, %xmm6
movsd   const_zero(%rip), %xmm8
maxsd   %xmm8, %xmm6
movsd   const_one(%rip), %xmm8
minsd   %xmm8, %xmm6         // a

movsd   8(%rsi), %xmm8       // u_C
movsd   8(%rdx), %xmm9       // u_{C+1}

ucomisd %xmm8, %xmm9
jb      .L_fl_then
movsd   const_one(%rip), %xmm5
jmp     .L_fl_done
.L_fl_then:
movsd   const_0_75(%rip), %xmm5
subsd   %xmm7, %xmm5
movsd   const_0_5_denom(%rip), %xmm7
divsd   %xmm7, %xmm5
movsd   const_zero(%rip), %xmm7
maxsd   %xmm7, %xmm5
movsd   const_one(%rip), %xmm7
minsd   %xmm7, %xmm5
maxsd   %xmm6, %xmm5
.L_fl_done:
movsd   %xmm5, 168(%rdi)     // store f_C

// --- Load prim ---
movdqu  (%rsi), %xmm0
movdqu  16(%rsi), %xmm1
movdqu  32(%rsi), %xmm2
movdqu  48(%rsi), %xmm3
movdqa  %xmm0, (%rdi)
movdqa  %xmm1, 16(%rdi)
movdqa  %xmm2, 32(%rdi)
movdqa  %xmm3, 48(%rdi)

// --- Reconstruction for v=0..6 ---
movq    $0, %rcx
movq    %r8, TMP_BASE(%rbp)      // save C-2 base
movq    %r9, TMP_BASE+8(%rbp)    // C-1
movq    %rsi, TMP_BASE+16(%rbp)  // C
movq    %rdx, TMP_BASE+24(%rbp)  // C+1
movq    %r11, TMP_BASE+32(%rbp)  // C+2
movsd   168(%rdi), TMP_BASE+40(%rbp) // f_C

.L_recon_loop:
// Load q_{-2}..q_2 for variable %rcx
movq    TMP_BASE(%rbp), %r8
movq    TMP_BASE+8(%rbp), %r9
movq    TMP_BASE+16(%rbp), %rsi
movq    TMP_BASE+24(%rbp), %rdx
movq    TMP_BASE+32(%rbp), %r11

movsd   (%r8,%rcx,8), %xmm0
movsd   (%r9,%rcx,8), %xmm1
movsd   (%rsi,%rcx,8), %xmm2
movsd   (%rdx,%rcx,8), %xmm3
movsd   (%r11,%rcx,8), %xmm4

// Save q_0
movsd   %xmm2, TMP_BASE+48(%rbp)

// Compute P1, P2, P3, M1, M2, M3
// P1 = 1/3 q_{-2} - 7/6 q_{-1} + 11/6 q_0
movsd   const_1_3(%rip), %xmm5
mulsd   %xmm0, %xmm5
movsd   const_7_6(%rip), %xmm6
mulsd   %xmm1, %xmm6
subsd   %xmm6, %xmm5
movsd   const_11_6(%rip), %xmm6
mulsd   %xmm2, %xmm6
addsd   %xmm6, %xmm5
movsd   %xmm5, TMP_BASE+56(%rbp)  // P1

// P2 = -1/6 q_{-1} + 5/6 q_0 + 1/3 q_1
movsd   const_1_6(%rip), %xmm5
mulsd   %xmm1, %xmm5
xorpd   abs_mask(%rip), %xmm5
movsd   const_5_6(%rip), %xmm6
mulsd   %xmm2, %xmm6
addsd   %xmm6, %xmm5
movsd   const_1_3(%rip), %xmm6
mulsd   %xmm3, %xmm6
addsd   %xmm6, %xmm5
movsd   %xmm5, TMP_BASE+64(%rbp)  // P2

// P3 = 1/3 q_0 + 5/6 q_1 - 1/6 q_2
movsd   const_1_3(%rip), %xmm5
mulsd   %xmm2, %xmm5
movsd   const_5_6(%rip), %xmm6
mulsd   %xmm3, %xmm6
addsd   %xmm6, %xmm5
movsd   const_1_6(%rip), %xmm6
mulsd   %xmm4, %xmm6
xorpd   abs_mask(%rip), %xmm6
addsd   %xmm6, %xmm5
movsd   %xmm5, TMP_BASE+72(%rbp)  // P3

// M1 = -1/6 q_{-2} + 5/6 q_{-1} + 1/3 q_0
movsd   const_1_6(%rip), %xmm5
mulsd   %xmm0, %xmm5
xorpd   abs_mask(%rip), %xmm5
movsd   const_5_6(%rip), %xmm6
mulsd   %xmm1, %xmm6
addsd   %xmm6, %xmm5
movsd   const_1_3(%rip), %xmm6
mulsd   %xmm2, %xmm6
addsd   %xmm6, %xmm5
movsd   %xmm5, TMP_BASE+80(%rbp)  // M1

// M2 = 1/3 q_{-1} + 5/6 q_0 - 1/6 q_1
movsd   const_1_3(%rip), %xmm5
mulsd   %xmm1, %xmm5
movsd   const_5_6(%rip), %xmm6
mulsd   %xmm2, %xmm6
addsd   %xmm6, %xmm5
movsd   const_1_6(%rip), %xmm6
mulsd   %xmm3, %xmm6
xorpd   abs_mask(%rip), %xmm6
addsd   %xmm6, %xmm5
movsd   %xmm5, TMP_BASE+88(%rbp)  // M2

// M3 = 11/6 q_0 - 7/6 q_1 + 1/3 q_2
movsd   const_11_6(%rip), %xmm5
mulsd   %xmm2, %xmm5
movsd   const_7_6(%rip), %xmm6
mulsd   %xmm3, %xmm6
subsd   %xmm6, %xmm5
movsd   const_1_3(%rip), %xmm6
mulsd   %xmm4, %xmm6
addsd   %xmm6, %xmm5
movsd   %xmm5, TMP_BASE+96(%rbp)  // M3

// beta1 = 13/12 (q_{-2} - 2q_{-1} + q_0)^2 + 1/4 (q_{-2} - 4q_{-1} + 3q_0)^2
movsd   %xmm0, %xmm5
movsd   %xmm1, %xmm6
addsd   %xmm6, %xmm6
subsd   %xmm6, %xmm5
addsd   %xmm2, %xmm5             // t1
movsd   %xmm0, %xmm6
movsd   %xmm1, %xmm7
addsd   %xmm7, %xmm7
addsd   %xmm7, %xmm7
subsd   %xmm7, %xmm6
movsd   %xmm2, %xmm7
addsd   %xmm7, %xmm7
addsd   %xmm2, %xmm7
addsd   %xmm7, %xmm6             // t2
mulsd   %xmm5, %xmm5
mulsd   %xmm6, %xmm6
movsd   const_13_12(%rip), %xmm7
mulsd   %xmm5, %xmm7
movsd   const_1_4(%rip), %xmm5
mulsd   %xmm6, %xmm5
addsd   %xmm5, %xmm7
movsd   %xmm7, TMP_BASE+104(%rbp) // beta1

// beta2 = 13/12 (q_{-1} - 2q_0 + q_1)^2 + 1/4 (q_{-1} - q_1)^2
movsd   %xmm1, %xmm5
movsd   %xmm2, %xmm6
addsd   %xmm6, %xmm6
subsd   %xmm6, %xmm5
addsd   %xmm3, %xmm5             // t1
movsd   %xmm1, %xmm6
subsd   %xmm3, %xmm6             // t2
mulsd   %xmm5, %xmm5
mulsd   %xmm6, %xmm6
movsd   const_13_12(%rip), %xmm7
mulsd   %xmm5, %xmm7
movsd   const_1_4(%rip), %xmm5
mulsd   %xmm6, %xmm5
addsd   %xmm5, %xmm7
movsd   %xmm7, TMP_BASE+112(%rbp) // beta2

// beta3 = 13/12 (q_0 - 2q_1 + q_2)^2 + 1/4 (3q_0 - 4q_1 + q_2)^2
movsd   %xmm2, %xmm5
movsd   %xmm3, %xmm6
addsd   %xmm6, %xmm6
subsd   %xmm6, %xmm5
addsd   %xmm4, %xmm5             // t1
movsd   %xmm2, %xmm6
addsd   %xmm6, %xmm6
addsd   %xmm2, %xmm6             // 3q_0
movsd   %xmm3, %xmm7
addsd   %xmm7, %xmm7
addsd   %xmm7, %xmm7             // 4q_1
subsd   %xmm7, %xmm6
addsd   %xmm4, %xmm6             // t2
mulsd   %xmm5, %xmm5
mulsd   %xmm6, %xmm6
movsd   const_13_12(%rip), %xmm7
mulsd   %xmm5, %xmm7
movsd   const_1_4(%rip), %xmm5
mulsd   %xmm6, %xmm5
addsd   %xmm5, %xmm7
movsd   %xmm7, TMP_BASE+120(%rbp) // beta3

// tau5 = |beta1 - beta3|
movsd   TMP_BASE+104(%rbp), %xmm5
subsd   %xmm7, %xmm5
andpd   abs_mask(%rip), %xmm5
movsd   %xmm5, TMP_BASE+128(%rbp) // tau5

// alpha+ and alpha-
movsd   TMP_BASE+104(%rbp), %xmm5  // beta1
movsd   TMP_BASE+112(%rbp), %xmm6  // beta2
movsd   TMP_BASE+120(%rbp), %xmm7  // beta3
movsd   const_1e_36(%rip), %xmm8
addsd   %xmm8, %xmm5
addsd   %xmm8, %xmm6
addsd   %xmm8, %xmm7

movsd   TMP_BASE+128(%rbp), %xmm8  // tau5
movsd   %xmm8, %xmm9
divsd   %xmm5, %xmm9
movsd   %xmm8, %xmm10
divsd   %xmm6, %xmm10
movsd   %xmm8, %xmm11
divsd   %xmm7, %xmm11

movsd   const_one(%rip), %xmm8
addsd   %xmm8, %xmm9
addsd   %xmm8, %xmm10
addsd   %xmm8, %xmm11

movsd   g_plus(%rip), %xmm5
mulsd   %xmm9, %xmm5
movsd   g_plus+8(%rip), %xmm6
mulsd   %xmm10, %xmm6
movsd   g_plus+16(%rip), %xmm7
mulsd   %xmm11, %xmm7

movsd   %xmm5, %xmm8
addsd   %xmm6, %xmm8
addsd   %xmm7, %xmm8             // sum_alpha+

movsd   TMP_BASE+128(%rbp), %xmm9
movsd   %xmm9, %xmm10
divsd   %xmm5, %xmm10? No, we need alpha-.
// Recompute alpha-:
movsd   TMP_BASE+128(%rbp), %xmm9
movsd   %xmm9, %xmm10
divsd   %xmm5, %xmm10? Wait, beta1 in %xmm5 but we overwrote. Let's reload.
movsd   TMP_BASE+104(%rbp), %xmm5
movsd   TMP_BASE+112(%rbp), %xmm6
movsd   TMP_BASE+120(%rbp), %xmm7
movsd   const_1e_36(%rip), %xmm8
addsd   %xmm8, %xmm5
addsd   %xmm8, %xmm6
addsd   %xmm8, %xmm7
movsd   TMP_BASE+128(%rbp), %xmm8
movsd   %xmm8, %xmm9
divsd   %xmm5, %xmm9
movsd   %xmm8, %xmm10
divsd   %xmm6, %xmm10
movsd   %xmm8, %xmm11
divsd   %xmm7, %xmm11
movsd   const_one(%rip), %xmm8
addsd   %xmm8, %xmm9
addsd   %xmm8, %xmm10
addsd   %xmm8, %xmm11
movsd   g_minus(%rip), %xmm5
mulsd   %xmm9, %xmm5
movsd   g_minus+8(%rip), %xmm6
mulsd   %xmm10, %xmm6
movsd   g_minus+16(%rip), %xmm7
mulsd   %xmm11, %xmm7
movsd   %xmm5, %xmm12
addsd   %xmm6, %xmm12
addsd   %xmm7, %xmm12            // sum_alpha-

// omega+ = alpha+ / sum_alpha+
movsd   TMP_BASE+56(%rbp), %xmm13  // P1
movsd   TMP_BASE+64(%rbp), %xmm14  // P2
movsd   TMP_BASE+72(%rbp), %xmm15  // P3
// We need alpha+ values. Recompute alpha+ sum and divide.
// Instead, let's compute omega+ directly:
movsd   g_plus(%rip), %xmm5
movsd   g_plus+8(%rip), %xmm6
movsd   g_plus+16(%rip), %xmm7
movsd   TMP_BASE+128(%rbp), %xmm8  // tau5
movsd   TMP_BASE+104(%rbp), %xmm9  // beta1
movsd   TMP_BASE+112(%rbp), %xmm10 // beta2
movsd   TMP_BASE+120(%rbp), %xmm11 // beta3
movsd   const_1e_36(%rip), %xmm12
addsd   %xmm12, %xmm9
addsd   %xmm12, %xmm10
addsd   %xmm12, %xmm11
movsd   %xmm8, %xmm13
divsd   %xmm9, %xmm13
movsd   %xmm8, %xmm14
divsd   %xmm10, %xmm14
movsd   %xmm8, %xmm15
divsd   %xmm11, %xmm15
movsd   const_one(%rip), %xmm8
addsd   %xmm8, %xmm13
addsd   %xmm8, %xmm14
addsd   %xmm8, %xmm15
mulsd   %xmm5, %xmm13
mulsd   %xmm6, %xmm14
mulsd   %xmm7, %xmm15
movsd   %xmm13, %xmm5
addsd   %xmm14, %xmm5
addsd   %xmm15, %xmm5            // sum_alpha+
divsd   %xmm5, %xmm13            // omega+_0
divsd   %xmm5, %xmm14            // omega+_1
divsd   %xmm5, %xmm15            // omega+_2

// omega-:
movsd   g_minus(%rip), %xmm5
movsd   g_minus+8(%rip), %xmm6
movsd   g_minus+16(%rip), %xmm7
movsd   TMP_BASE+128(%rbp), %xmm8
movsd   TMP_BASE+104(%rbp), %xmm9
movsd   TMP_BASE+112(%rbp), %xmm10
movsd   TMP_BASE+120(%rbp), %xmm11
movsd   const_1e_36(%rip), %xmm12
addsd   %xmm12, %xmm9
addsd   %xmm12, %xmm10
addsd   %xmm12, %xmm11
movsd   %xmm8, %xmm13
divsd   %xmm9, %xmm13
movsd   %xmm8, %xmm14
divsd   %xmm10, %xmm14
movsd   %xmm8, %xmm15
divsd   %xmm11, %xmm15
movsd   const_one(%rip), %xmm8
addsd   %xmm8, %xmm13
addsd   %xmm8, %xmm14
addsd   %xmm8, %xmm15
mulsd   %xmm5, %xmm13
mulsd   %xmm6, %xmm14
mulsd   %xmm7, %xmm15
movsd   %xmm13, %xmm5
addsd   %xmm14, %xmm5
addsd   %xmm15, %xmm5            // sum_alpha-
divsd   %xmm5, %xmm13            // omega-_0
divsd   %xmm5, %xmm14            // omega-_1
divsd   %xmm5, %xmm15            // omega-_2

// q+ = f_C * (omega+_0*P1 + omega+_1*P2 + omega+_2*P3) + (1-f_C)*q_0
movsd   TMP_BASE+40(%rbp), %xmm5  // f_C
movsd   TMP_BASE+48(%rbp), %xmm6  // q_0
movsd   const_one(%rip), %xmm7
subsd   %xmm5, %xmm7              // 1-f_C
movsd   TMP_BASE+56(%rbp), %xmm8  // P1
movsd   TMP_BASE+64(%rbp), %xmm9  // P2
movsd   TMP_BASE+72(%rbp), %xmm10 // P3
mulsd   %xmm13, %xmm8             // omega+_0 * P1
mulsd   %xmm14, %xmm9             // omega+_1 * P2
mulsd   %xmm15, %xmm10            // omega+_2 * P3
addsd   %xmm9, %xmm8
addsd   %xmm10, %xmm8
mulsd   %xmm5, %xmm8              // f_C * sum
mulsd   %xmm7, %xmm6              // (1-f_C)*q_0
addsd   %xmm6, %xmm8              // q+
movsd   %xmm8, 56(%rdi,%rcx,8)    // store q+_C[v]

// q- = f_C * (omega-_0*M1 + omega-_1*M2 + omega-_2*M3) + (1-f_C)*q_0
movsd   TMP_BASE+80(%rbp), %xmm8  // M1
movsd   TMP_BASE+88(%rbp), %xmm9  // M2
movsd   TMP_BASE+96(%rbp), %xmm10 // M3
mulsd   %xmm13, %xmm8? Wait, omega-_0 in %xmm13? We overwrote omega+_0 with omega-_0 in %xmm13.
// Actually, omega-_0 in %xmm13, omega-_1 in %xmm14, omega-_2 in %xmm15.
mulsd   %xmm13, %xmm8
mulsd   %xmm14, %xmm9
mulsd   %xmm15, %xmm10
addsd   %xmm9, %xmm8
addsd   %xmm10, %xmm8
mulsd   %xmm5, %xmm8              // f_C * sum
movsd   TMP_BASE+48(%rbp), %xmm6  // q_0
mulsd   %xmm7, %xmm6              // (1-f_C)*q_0
addsd   %xmm6, %xmm8              // q-
movsd   %xmm8, 112(%rdi,%rcx,8)   // store q-_C[v]

// Check condition (q+ - q_0)*(q_0 - q-) <= 0
movsd   56(%rdi,%rcx,8), %xmm5    // q+
movsd   112(%rdi,%rcx,8), %xmm6   // q-
movsd   TMP_BASE+48(%rbp), %xmm7  // q_0
movsd   %xmm5, %xmm8
subsd   %xmm7, %xmm8              // q+ - q_0
movsd   %xmm7, %xmm9
subsd   %xmm6, %xmm9              // q_0 - q-
mulsd   %xmm9, %xmm8
ucomisd const_zero(%rip), %xmm8
jg      .L_no_flatten_v
// condition true: set both to q_0
movsd   %xmm7, 56(%rdi,%rcx,8)
movsd   %xmm7, 112(%rdi,%rcx,8)
.L_no_flatten_v:

incq    %rcx
cmpq    $7, %rcx
jne     .L_recon_loop

// Return
movq    -8(%rbp), %r11
jmp     *%r11

// ================================================================
// Main loop
// ================================================================
// Compute initial cells A=-1, B=0
movq    $-1, %rax
leaq    CELL_A_PRIM(%rbp), %rdi
leaq    1f, %r11
jmp     compute_cell
1:
movq    $0, %rax
leaq    CELL_B_PRIM(%rbp), %rdi
leaq    2f, %r11
jmp     compute_cell
2:

.L_face_loop:
cmpq    %r12, %r10
jg      .L_face_done

testq   %r10, %r10
jz      .L_first_face_done

// Copy B -> A (22 doubles = 176 bytes)
movdqu  CELL_B_PRIM(%rbp), %xmm0
movdqu  CELL_B_PRIM+16(%rbp), %xmm1
movdqu  CELL_B_PRIM+32(%rbp), %xmm2
movdqu  CELL_B_PRIM+48(%rbp), %xmm3
movdqu  CELL_B_PRIM+64(%rbp), %xmm4
movdqu  CELL_B_PRIM+80(%rbp), %xmm5
movdqu  CELL_B_PRIM+96(%rbp), %xmm6
movdqu  CELL_B_PRIM+112(%rbp), %xmm7
movdqu  CELL_B_PRIM+128(%rbp), %xmm8
movdqu  CELL_B_PRIM+144(%rbp), %xmm9
movdqu  CELL_B_PRIM+160(%rbp), %xmm10
movdqa  %xmm0, CELL_A_PRIM(%rbp)
movdqa  %xmm1, CELL_A_PRIM+16(%rbp)
movdqa  %xmm2, CELL_A_PRIM+32(%rbp)
movdqa  %xmm3, CELL_A_PRIM+48(%rbp)
movdqa  %xmm4, CELL_A_PRIM+64(%rbp)
movdqa  %xmm5, CELL_A_PRIM+80(%rbp)
movdqa  %xmm6, CELL_A_PRIM+96(%rbp)
movdqa  %xmm7, CELL_A_PRIM+112(%rbp)
movdqa  %xmm8, CELL_A_PRIM+128(%rbp)
movdqa  %xmm9, CELL_A_PRIM+144(%rbp)
movdqa  %xmm10, CELL_A_PRIM+160(%rbp)

// Compute new B = f
movq    %r10, %rax
leaq    CELL_B_PRIM(%rbp), %rdi
leaq    3f, %r11
jmp     compute_cell
3:

.L_first_face_done:
// V_L = qplus_A, V_R = qminus_B
movdqu  CELL_A_QPLUS(%rbp), %xmm0
movdqu  CELL_A_QPLUS+16(%rbp), %xmm1
movdqu  CELL_A_QPLUS+32(%rbp), %xmm2
movdqu  CELL_A_QPLUS+48(%rbp), %xmm3
movdqa  %xmm0, V_L(%rbp)
movdqa  %xmm1, V_L+16(%rbp)
movdqa  %xmm2, V_L+32(%rbp)
movdqa  %xmm3, V_L+48(%rbp)

movdqu  CELL_B_QMINUS(%rbp), %xmm0
movdqu  CELL_B_QMINUS+16(%rbp), %xmm1
movdqu  CELL_B_QMINUS+32(%rbp), %xmm2
movdqu  CELL_B_QMINUS+48(%rbp), %xmm3
movdqa  %xmm0, V_R(%rbp)
movdqa  %xmm1, V_R+16(%rbp)
movdqa  %xmm2, V_R+32(%rbp)
movdqa  %xmm3, V_R+48(%rbp)

// Apply floors to V_L and V_R density and pressure
movsd   -64(%rbp), %xmm0      // smalldens
movsd   -72(%rbp), %xmm1      // smallpres
// V_L: rho at +0, p at +32
maxsd   %xmm0, V_L(%rbp)
maxsd   %xmm1, V_L+32(%rbp)
// V_R:
maxsd   %xmm0, V_R(%rbp)
maxsd   %xmm1, V_R+32(%rbp)

// Shock flag H = (shock_A != 0) or (shock_B != 0)
// shock array: shock[i+1] for cell i. Cell A = f-1, Cell B = f.
// shock_A = shock[f], shock_B = shock[f+1]
movq    %r10, %rax
movslq  (%r14,%rax,4), %rcx   // shock[f] (long = 4 or 8 bytes? "long" is 8 bytes in x86-64 System V)
// Wait: "long" in C is 8 bytes on Linux x86-64. So shock is long* = 8 bytes each.
// shock[i+1] -> shock + 8*(i+1). For cell f-1: i = f-1 -> index f. So shock[f] at offset 8*f.
movq    (%r14,%rax,8), %rcx   // shock_A
movq    8(%r14,%rax,8), %rdx  // shock_B
testq   %rcx, %rcx
jne     .L_H_true
testq   %rdx, %rdx
jne     .L_H_true
movq    $0, %rcx              // H = 0
jmp     .L_H_done
.L_H_true:
movq    $1, %rcx              // H = 1
.L_H_done:
movq    %rcx, TMP_BASE(%rbp)  // save H

// ================================================================
// Riemann solver
// ================================================================
// Load V_L and V_R into registers
// V_L: rho_L, u_L, v_L, w_L, p_L, gamma_L, eps_L
// V_R: rho_R, u_R, v_R, w_R, p_R, gamma_R, eps_R
movsd   V_L(%rbp), %xmm0      // rho_L
movsd   V_L+8(%rbp), %xmm1    // u_L
movsd   V_L+16(%rbp), %xmm2   // v_L
movsd   V_L+24(%rbp), %xmm3   // w_L
movsd   V_L+32(%rbp), %xmm4   // p_L
movsd   V_L+40(%rbp), %xmm5   // gamma_L
movsd   V_L+48(%rbp), %xmm6   // eps_L

movsd   V_R(%rbp), %xmm7      // rho_R
movsd   V_R+8(%rbp), %xmm8    // u_R
movsd   V_R+16(%rbp), %xmm9   // v_R
movsd   V_R+24(%rbp), %xmm10  // w_R
movsd   V_R+32(%rbp), %xmm11  // p_R
movsd   V_R+40(%rbp), %xmm12  // gamma_R
movsd   V_R+48(%rbp), %xmm13  // eps_R

// Check tiny floors: if (0 < rho_s < tiny) or (0 < p_s < tiny) for either side -> F^R = 0
movsd   -56(%rbp), %xmm14     // tiny
movsd   const_zero(%rip), %xmm15

// Left side
ucomisd %xmm15, %xmm0
jbe     .L_tiny_flux          // rho_L <= 0
ucomisd %xmm14, %xmm0
jb      .L_tiny_flux          // 0 < rho_L < tiny
ucomisd %xmm15, %xmm4
jbe     .L_tiny_flux
ucomisd %xmm14, %xmm4
jb      .L_tiny_flux
// Right side
ucomisd %xmm15, %xmm7
jbe     .L_tiny_flux
ucomisd %xmm14, %xmm7
jb      .L_tiny_flux
ucomisd %xmm15, %xmm11
jbe     .L_tiny_flux
ucomisd %xmm14, %xmm11
jb      .L_tiny_flux

// Compute sound speeds
movsd   %xmm5, %xmm14         // gamma_L
mulsd   %xmm4, %xmm14         // gamma_L * p_L
divsd   %xmm0, %xmm14         // a_L^2
sqrtsd  %xmm14, %xmm14        // c_L

movsd   %xmm12, %xmm15        // gamma_R
mulsd   %xmm11, %xmm15        // gamma_R * p_R
divsd   %xmm7, %xmm15         // a_R^2
sqrtsd  %xmm15, %xmm15        // c_R

// S_L = min(u_L - c_L, u_R - c_R)
// S_R = max(u_L + c_L, u_R + c_R)
movsd   %xmm1, %xmm5
subsd   %xmm14, %xmm5         // u_L - c_L
movsd   %xmm8, %xmm6
subsd   %xmm15, %xmm6         // u_R - c_R
minsd   %xmm6, %xmm5          // S_L in %xmm5

movsd   %xmm1, %xmm6
addsd   %xmm14, %xmm6         // u_L + c_L
movsd   %xmm8, %xmm7
addsd   %xmm15, %xmm7         // u_R + c_R
maxsd   %xmm7, %xmm6          // S_R in %xmm6

// Compute fluxes F_L, F_R and conserved variables U_L, U_R
// E_s = 0.5 * rho * (u^2+v^2+w^2) + eps
// U = (rho, rho*u, rho*v, rho*w, E)
// F = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u)

// Left
movsd   %xmm1, %xmm7
mulsd   %xmm7, %xmm7          // u_L^2
movsd   %xmm2, %xmm8
mulsd   %xmm8, %xmm8          // v_L^2
movsd   %xmm3, %xmm9
mulsd   %xmm9, %xmm9          // w_L^2
addsd   %xmm8, %xmm7
addsd   %xmm9, %xmm7          // u^2+v^2+w^2
mulsd   %xmm0, %xmm7          // rho * |u|^2
movsd   const_half(%rip), %xmm8
mulsd   %xmm8, %xmm7          // 0.5 * rho * |u|^2
addsd   %xmm6, %xmm7          // E_L = 0.5*rho*|u|^2 + eps_L

// U_L components:
movsd   %xmm0, TMP_BASE+16(%rbp)      // rho_L
movsd   %xmm1, %xmm8
mulsd   %xmm0, %xmm8
movsd   %xmm8, TMP_BASE+24(%rbp)      // rho_L*u_L
movsd   %xmm2, %xmm8
mulsd   %xmm0, %xmm8
movsd   %xmm8, TMP_BASE+32(%rbp)      // rho_L*v_L
movsd   %xmm3, %xmm8
mulsd   %xmm0, %xmm8
movsd   %xmm8, TMP_BASE+40(%rbp)      // rho_L*w_L
movsd   %xmm7, TMP_BASE+48(%rbp)      // E_L

// F_L components:
movsd   %xmm8, %xmm9              // rho_L*u_L (already in %xmm8)
movsd   %xmm9, TMP_BASE+56(%rbp)  // F_L[0] = rho_L*u_L
movsd   %xmm1, %xmm10
mulsd   %xmm9, %xmm10             // rho_L*u_L^2
addsd   %xmm4, %xmm10             // + p_L
movsd   %xmm10, TMP_BASE+64(%rbp) // F_L[1]
movsd   %xmm2, %xmm10
mulsd   %xmm9, %xmm10             // rho_L*u_L*v_L
movsd   %xmm10, TMP_BASE+72(%rbp) // F_L[2]
movsd   %xmm3, %xmm10
mulsd   %xmm9, %xmm10             // rho_L*u_L*w_L
movsd   %xmm10, TMP_BASE+80(%rbp) // F_L[3]
movsd   %xmm7, %xmm10
addsd   %xmm4, %xmm10             // E_L + p_L
mulsd   %xmm1, %xmm10             // * u_L
movsd   %xmm10, TMP_BASE+88(%rbp) // F_L[4]

// Right
movsd   %xmm8, %xmm7              // u_R
mulsd   %xmm7, %xmm7
movsd   %xmm9, %xmm8              // v_R
mulsd   %xmm8, %xmm8
movsd   %xmm10, %xmm11            // w_R
mulsd   %xmm11, %xmm11
addsd   %xmm8, %xmm7
addsd   %xmm11, %xmm7
mulsd   %xmm7, %xmm7? Wait, rho_R in %xmm7? No, rho_R in %xmm7 was overwritten. Need to reload.
// We have rho_R in %xmm7? Actually %xmm7 held rho_R but we used it for u_R. Let's reload from V_R.
movsd   V_R(%rbp), %xmm7          // rho_R
movsd   V_R+8(%rbp), %xmm8        // u_R
movsd   V_R+16(%rbp), %xmm9       // v_R
movsd   V_R+24(%rbp), %xmm10      // w_R
movsd   V_R+32(%rbp), %xmm11      // p_R
movsd   V_R+48(%rbp), %xmm12      // eps_R

movsd   %xmm8, %xmm13
mulsd   %xmm13, %xmm13            // u_R^2
movsd   %xmm9, %xmm14
mulsd   %xmm14, %xmm14            // v_R^2
movsd   %xmm10, %xmm15
mulsd   %xmm15, %xmm15            // w_R^2
addsd   %xmm14, %xmm13
addsd   %xmm15, %xmm13
mulsd   %xmm7, %xmm13
movsd   const_half(%rip), %xmm14
mulsd   %xmm14, %xmm13
addsd   %xmm12, %xmm13            // E_R

// U_R
movsd   %xmm7, TMP_BASE+96(%rbp)      // rho_R
movsd   %xmm8, %xmm14
mulsd   %xmm7, %xmm14
movsd   %xmm14, TMP_BASE+104(%rbp)    // rho_R*u_R
movsd   %xmm9, %xmm14
mulsd   %xmm7, %xmm14
movsd   %xmm14, TMP_BASE+112(%rbp)    // rho_R*v_R
movsd   %xmm10, %xmm14
mulsd   %xmm7, %xmm14
movsd   %xmm14, TMP_BASE+120(%rbp)    // rho_R*w_R
movsd   %xmm13, TMP_BASE+128(%rbp)    // E_R

// F_R
movsd   %xmm14, %xmm15            // rho_R*u_R
movsd   %xmm15, TMP_BASE+136(%rbp) // F_R[0]
movsd   %xmm8, %xmm14
mulsd   %xmm15, %xmm14            // rho_R*u_R^2
addsd   %xmm11, %xmm14            // + p_R
movsd   %xmm14, TMP_BASE+144(%rbp) // F_R[1]
movsd   %xmm9, %xmm14
mulsd   %xmm15, %xmm14            // rho_R*u_R*v_R
movsd   %xmm14, TMP_BASE+152(%rbp) // F_R[2]
movsd   %xmm10, %xmm14
mulsd   %xmm15, %xmm14            // rho_R*u_R*w_R
movsd   %xmm14, TMP_BASE+160(%rbp) // F_R[3]
movsd   %xmm13, %xmm14
addsd   %xmm11, %xmm14            // E_R + p_R
mulsd   %xmm8, %xmm14             // * u_R
movsd   %xmm14, TMP_BASE+168(%rbp) // F_R[4]

// Compute q* = (rho_R*u_R*(S_R - u_R) - rho_L*u_L*(S_L - u_L) + p_L - p_R) / (rho_R*(S_R - u_R) - rho_L*(S_L - u_L))
movsd   TMP_BASE+24(%rbp), %xmm0  // rho_L*u_L
movsd   TMP_BASE+104(%rbp), %xmm1 // rho_R*u_R
movsd   %xmm5, %xmm2              // S_L
movsd   %xmm6, %xmm3              // S_R
movsd   V_L+8(%rbp), %xmm4        // u_L
movsd   V_R+8(%rbp), %xmm5        // u_R
movsd   V_L+32(%rbp), %xmm6       // p_L
movsd   V_R+32(%rbp), %xmm7       // p_R
movsd   TMP_BASE+16(%rbp), %xmm8  // rho_L
movsd   TMP_BASE+96(%rbp), %xmm9  // rho_R

movsd   %xmm3, %xmm10             // S_R
subsd   %xmm5, %xmm10             // S_R - u_R
movsd   %xmm2, %xmm11             // S_L
subsd   %xmm4, %xmm11             // S_L - u_L

movsd   %xmm1, %xmm12             // rho_R*u_R
mulsd   %xmm10, %xmm12            // rho_R*u_R*(S_R - u_R)
movsd   %xmm0, %xmm13             // rho_L*u_L
mulsd   %xmm11, %xmm13            // rho_L*u_L*(S_L - u_L)
subsd   %xmm13, %xmm12
addsd   %xmm6, %xmm12
subsd   %xmm7, %xmm12             // numerator

movsd   %xmm9, %xmm13             // rho_R
mulsd   %xmm10, %xmm13            // rho_R*(S_R - u_R)
movsd   %xmm8, %xmm14             // rho_L
mulsd   %xmm11, %xmm14            // rho_L*(S_L - u_L)
subsd   %xmm14, %xmm13            // denominator

divsd   %xmm13, %xmm12            // q* in %xmm12

// p* = rho_L * (S_L - u_L) * (q* - u_L) + p_L
movsd   %xmm11, %xmm13            // S_L - u_L
movsd   %xmm12, %xmm14            // q*
subsd   %xmm4, %xmm14             // q* - u_L
mulsd   %xmm8, %xmm13             // rho_L * (S_L - u_L)
mulsd   %xmm14, %xmm13            // * (q* - u_L)
addsd   %xmm6, %xmm13             // + p_L -> p* in %xmm13

// U*_L and U*_R
// D_L = S_L - q*, N_L = S_L - u_L
movsd   %xmm2, %xmm14             // S_L
subsd   %xmm12, %xmm14            // D_L
movsd   %xmm11, %xmm15            // N_L = S_L - u_L

// U*_L = (rho_L * N_L / D_L, (rho_L * N_L / D_L)*q*, rho_L*v_L*N_L/D_L, rho_L*w_L*N_L/D_L, (E_L*N_L + p* q* - p_L*u_L)/D_L)
movsd   %xmm8, %xmm0              // rho_L
mulsd   %xmm15, %xmm0             // rho_L * N_L
divsd   %xmm14, %xmm0             // rho_L * N_L / D_L -> rho*_L
movsd   %xmm0, TMP_BASE+176(%rbp) // U*_L[0]
movsd   %xmm0, %xmm1
mulsd   %xmm12, %xmm1             // rho*_L * q*
movsd   %xmm1, TMP_BASE+184(%rbp) // U*_L[1]
movsd   TMP_BASE+32(%rbp), %xmm1  // rho_L*v_L
mulsd   %xmm15, %xmm1
divsd   %xmm14, %xmm1
movsd   %xmm1, TMP_BASE+192(%rbp) // U*_L[2]
movsd   TMP_BASE+40(%rbp), %xmm1  // rho_L*w_L
mulsd   %xmm15, %xmm1
divsd   %xmm14, %xmm1
movsd   %xmm1, TMP_BASE+200(%rbp) // U*_L[3]
// Energy: (E_L*N_L + p* q* - p_L*u_L)/D_L
movsd   TMP_BASE+48(%rbp), %xmm1  // E_L
mulsd   %xmm15, %xmm1             // E_L * N_L
movsd   %xmm13, %xmm2             // p*
mulsd   %xmm12, %xmm2             // p* * q*
addsd   %xmm2, %xmm1
movsd   %xmm6, %xmm2              // p_L
mulsd   %xmm4, %xmm2              // p_L * u_L
subsd   %xmm2, %xmm1
divsd   %xmm14, %xmm1
movsd   %xmm1, TMP_BASE+208(%rbp) // U*_L[4]

// U*_R: D_R = S_R - q*, N_R = S_R - u_R
movsd   %xmm3, %xmm14             // S_R
subsd   %xmm12, %xmm14            // D_R
movsd   %xmm10, %xmm15            // N_R = S_R - u_R

movsd   %xmm9, %xmm0              // rho_R
mulsd   %xmm15, %xmm0
divsd   %xmm14, %xmm0             // rho*_R
movsd   %xmm0, TMP_BASE+216(%rbp)
movsd   %xmm0, %xmm1
mulsd   %xmm12, %xmm1
movsd   %xmm1, TMP_BASE+224(%rbp)
movsd   TMP_BASE+112(%rbp), %xmm1 // rho_R*v_R
mulsd   %xmm15, %xmm1
divsd   %xmm14, %xmm1
movsd   %xmm1, TMP_BASE+232(%rbp)
movsd   TMP_BASE+120(%rbp), %xmm1 // rho_R*w_R
mulsd   %xmm15, %xmm1
divsd   %xmm14, %xmm1
movsd   %xmm1, TMP_BASE+240(%rbp)
// Energy:
movsd   TMP_BASE+128(%rbp), %xmm1 // E_R
mulsd   %xmm15, %xmm1
movsd   %xmm13, %xmm2
mulsd   %xmm12, %xmm2
addsd   %xmm2, %xmm1
movsd   %xmm7, %xmm2              // p_R
mulsd   %xmm5, %xmm2              // p_R * u_R
subsd   %xmm2, %xmm1
divsd   %xmm14, %xmm1
movsd   %xmm1, TMP_BASE+248(%rbp)

// Now compute F^R
// F^R = F_L if S_L >= 0
//       F_L + S_L (U*_L - U_L) if S_L < 0 and q* >= 0
//       F_R + S_R (U*_R - U_R) if S_L < 0, q* < 0 and S_R >= 0
//       F_R otherwise
ucomisd   const_zero(%rip), %xmm5     // S_L >= 0?
jnb       .L_FL
// S_L < 0
ucomisd   const_zero(%rip), %xmm12    // q* >= 0?
jnb       .L_FL_SL
// q* < 0
ucomisd   const_zero(%rip), %xmm6     // S_R >= 0?
jnb       .L_FR_SR
// S_R < 0 -> F_R
jmp       .L_FR
.L_FL_SL:
 // F_L + S_L (U*_L - U_L)
movsd   TMP_BASE+56(%rbp), %xmm0  // F_L[0]
movsd   TMP_BASE+176(%rbp), %xmm1 // U*_L[0]
movsd   TMP_BASE+16(%rbp), %xmm2  // U_L[0]
subsd   %xmm2, %xmm1
mulsd   %xmm5, %xmm1              // S_L * (U*_L - U_L)
addsd   %xmm1, %xmm0
movsd   %xmm0, F_R(%rbp)
movsd   TMP_BASE+64(%rbp), %xmm0
movsd   TMP_BASE+184(%rbp), %xmm1
movsd   TMP_BASE+24(%rbp), %xmm2
subsd   %xmm2, %xmm1
mulsd   %xmm5, %xmm1
addsd   %xmm1, %xmm0
movsd   %xmm0, F_R+8(%rbp)
movsd   TMP_BASE+72(%rbp), %xmm0
movsd   TMP_BASE+192(%rbp), %xmm1
movsd   TMP_BASE+32(%rbp), %xmm2
subsd   %xmm2, %xmm1
mulsd   %xmm5, %xmm1
addsd   %xmm1, %xmm0
movsd   %xmm0, F_R+16(%rbp)
movsd   TMP_BASE+80(%rbp), %xmm0
movsd   TMP_BASE+200(%rbp), %xmm1
movsd   TMP_BASE+40(%rbp), %xmm2
subsd   %xmm2, %xmm1
mulsd   %xmm5, %xmm1
addsd   %xmm1, %xmm0
movsd   %xmm0, F_R+24(%rbp)
movsd   TMP_BASE+88(%rbp), %xmm0
movsd   TMP_BASE+208(%rbp), %xmm1
movsd   TMP_BASE+48(%rbp), %xmm2
subsd   %xmm2, %xmm1
mulsd   %xmm5, %xmm1
addsd   %xmm1, %xmm0
movsd   %xmm0, F_R+32(%rbp)
jmp       .L_F_done
.L_FR_SR:
 // F_R + S_R (U*_R - U_R)
movsd   TMP_BASE+136(%rbp), %xmm0
movsd   TMP_BASE+216(%rbp), %xmm1
movsd   TMP_BASE+96(%rbp), %xmm2
subsd   %xmm2, %xmm1
mulsd   %xmm6, %xmm1
addsd   %xmm1, %xmm0
movsd   %xmm0, F_R(%rbp)
movsd   TMP_BASE+144(%rbp), %xmm0
movsd   TMP_BASE+224(%rbp), %xmm1
movsd   TMP_BASE+104(%rbp), %xmm2
subsd   %xmm2, %xmm1
mulsd   %xmm6, %xmm1
addsd   %xmm1, %xmm0
movsd   %xmm0, F_R+8(%rbp)
movsd   TMP_BASE+152(%rbp), %xmm0
movsd   TMP_BASE+232(%rbp), %xmm1
movsd   TMP_BASE+112(%rbp), %xmm2
subsd   %xmm2, %xmm1
mulsd   %xmm6, %xmm1
addsd   %xmm1, %xmm0
movsd   %xmm0, F_R+16(%rbp)
movsd   TMP_BASE+160(%rbp), %xmm0
movsd   TMP_BASE+240(%rbp), %xmm1
movsd   TMP_BASE+120(%rbp), %xmm2
subsd   %xmm2, %xmm1
mulsd   %xmm6, %xmm1
addsd   %xmm1, %xmm0
movsd   %xmm0, F_R+24(%rbp)
movsd   TMP_BASE+168(%rbp), %xmm0
movsd   TMP_BASE+248(%rbp), %xmm1
movsd   TMP_BASE+128(%rbp), %xmm2
subsd   %xmm2, %xmm1
mulsd   %xmm6, %xmm1
addsd   %xmm1, %xmm0
movsd   %xmm0, F_R+32(%rbp)
jmp       .L_F_done
.L_FR:
 // F_R
movdqu  TMP_BASE+136(%rbp), %xmm0
movdqu  TMP_BASE+152(%rbp), %xmm1
movdqu  TMP_BASE+168(%rbp), %xmm2
movdqa  %xmm0, F_R(%rbp)
movdqa  %xmm1, F_R+16(%rbp)
movdqa  %xmm2, F_R+32(%rbp) // only 5 doubles, last 3 of xmm2 unused
jmp       .L_F_done
.L_FL:
 // F_L
movdqu  TMP_BASE+56(%rbp), %xmm0
movdqu  TMP_BASE+72(%rbp), %xmm1
movdqu  TMP_BASE+88(%rbp), %xmm2
movdqa  %xmm0, F_R(%rbp)
movdqa  %xmm1, F_R+16(%rbp)
movdqa  %xmm2, F_R+32(%rbp)
.L_F_done:

// Hybrid flux if hybrid != 0 and H
movq    %r15, %rax
testq   %rax, %rax
jz      .L_no_hybrid
movq    TMP_BASE(%rbp), %rax   // H
testq   %rax, %rax
jz      .L_no_hybrid

// Hybrid: F^R = F_L if S_L > 0; F_R if S_L <= 0 and S_R < 0; (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) otherwise
ucomisd   const_zero(%rip), %xmm5     // S_L > 0?
ja        .L_hyb_FL
ucomisd   const_zero(%rip), %xmm6     // S_R < 0?
jb        .L_hyb_FR
// Otherwise: (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L)
movsd   %xmm5, %xmm7      // S_L
movsd   %xmm6, %xmm8      // S_R
movsd   %xmm8, %xmm9
subsd   %xmm7, %xmm9      // S_R - S_L
movsd   %xmm7, %xmm10
mulsd   %xmm8, %xmm10     // S_R * S_L

// Compute for each component
// mass: (S_R*F_L[0] - S_L*F_R[0] + S_R*S_L*(U_R[0]-U_L[0])) / (S_R - S_L)
movsd   TMP_BASE+56(%rbp), %xmm0  // F_L[0]
movsd   TMP_BASE+136(%rbp), %xmm1 // F_R[0]
movsd   TMP_BASE+16(%rbp), %xmm2  // U_L[0]
movsd   TMP_BASE+96(%rbp), %xmm3  // U_R[0]
mulsd   %xmm8, %xmm0
mulsd   %xmm7, %xmm1
subsd   %xmm1, %xmm0
movsd   %xmm2, %xmm1
subsd   %xmm3, %xmm1? Wait U_R - U_L
subsd   %xmm2, %xmm3
mulsd   %xmm10, %xmm3
addsd   %xmm3, %xmm0
divsd   %xmm9, %xmm0
movsd   %xmm0, F_R(%rbp)

// x-momentum
movsd   TMP_BASE+64(%rbp), %xmm0
movsd   TMP_BASE+144(%rbp), %xmm1
movsd   TMP_BASE+24(%rbp), %xmm2
movsd   TMP_BASE+104(%rbp), %xmm3
mulsd   %xmm8, %xmm0
mulsd   %xmm7, %xmm1
subsd   %xmm1, %xmm0
subsd   %xmm2, %xmm3
mulsd   %xmm10, %xmm3
addsd   %xmm3, %xmm0
divsd   %xmm9, %xmm0
movsd   %xmm0, F_R+8(%rbp)

// y-momentum
movsd   TMP_BASE+72(%rbp), %xmm0
movsd   TMP_BASE+152(%rbp), %xmm1
movsd   TMP_BASE+32(%rbp), %xmm2
movsd   TMP_BASE+112(%rbp), %xmm3
mulsd   %xmm8, %xmm0
mulsd   %xmm7, %xmm1
subsd   %xmm1, %xmm0
subsd   %xmm2, %xmm3
mulsd   %xmm10, %xmm3
addsd   %xmm3, %xmm0
divsd   %xmm9, %xmm0
movsd   %xmm0, F_R+16(%rbp)

// z-momentum
movsd   TMP_BASE+80(%rbp), %xmm0
movsd   TMP_BASE+160(%rbp), %xmm1
movsd   TMP_BASE+40(%rbp), %xmm2
movsd   TMP_BASE+120(%rbp), %xmm3
mulsd   %xmm8, %xmm0
mulsd   %xmm7, %xmm1
subsd   %xmm1, %xmm0
subsd   %xmm2, %xmm3
mulsd   %xmm10, %xmm3
addsd   %xmm3, %xmm0
divsd   %xmm9, %xmm0
movsd   %xmm0, F_R+24(%rbp)

// energy
movsd   TMP_BASE+88(%rbp), %xmm0
movsd   TMP_BASE+168(%rbp), %xmm1
movsd   TMP_BASE+48(%rbp), %xmm2
movsd   TMP_BASE+128(%rbp), %xmm3
mulsd   %xmm8, %xmm0
mulsd   %xmm7, %xmm1
subsd   %xmm1, %xmm0
subsd   %xmm2, %xmm3
mulsd   %xmm10, %xmm3
addsd   %xmm3, %xmm0
divsd   %xmm9, %xmm0
movsd   %xmm0, F_R+32(%rbp)
jmp       .L_no_hybrid
.L_hyb_FL:
movdqu  TMP_BASE+56(%rbp), %xmm0
movdqu  TMP_BASE+72(%rbp), %xmm1
movdqu  TMP_BASE+88(%rbp), %xmm2
movdqa  %xmm0, F_R(%rbp)
movdqa  %xmm1, F_R+16(%rbp)
movdqa  %xmm2, F_R+32(%rbp)
jmp       .L_no_hybrid
.L_hyb_FR:
movdqu  TMP_BASE+136(%rbp), %xmm0
movdqu  TMP_BASE+152(%rbp), %xmm1
movdqu  TMP_BASE+168(%rbp), %xmm2
movdqa  %xmm0, F_R(%rbp)
movdqa  %xmm1, F_R+16(%rbp)
movdqa  %xmm2, F_R+32(%rbp)
.L_no_hybrid:

// ================================================================
// Artificial viscosity
// ================================================================
// nu = cvisc * max(u_A - u_B, 0)
// u_A from prim_A (CELL_A_PRIM+8), u_B from prim_B (CELL_B_PRIM+8)
movsd   CELL_A_PRIM+8(%rbp), %xmm0
movsd   CELL_B_PRIM+8(%rbp), %xmm1
subsd   %xmm1, %xmm0
movsd   const_zero(%rip), %xmm1
maxsd   %xmm1, %xmm0
movsd   -80(%rbp), %xmm1      // cvisc
mulsd   %xmm1, %xmm0          // nu in %xmm0

// W_A = (rho_A, rho_A*u_A, E^v_A)
// E^v_A = 0.5*rho_A*(u_A^2+v_A^2+w_A^2) + eps_A
movsd   CELL_A_PRIM(%rbp), %xmm1      // rho_A
movsd   CELL_A_PRIM+8(%rbp), %xmm2    // u_A
movsd   CELL_A_PRIM+16(%rbp), %xmm3   // v_A
movsd   CELL_A_PRIM+24(%rbp), %xmm4   // w_A
movsd   CELL_A_PRIM+48(%rbp), %xmm5   // eps_A
mulsd   %xmm2, %xmm2
mulsd   %xmm3, %xmm3
mulsd   %xmm4, %xmm4
addsd   %xmm3, %xmm2
addsd   %xmm4, %xmm2
mulsd   %xmm1, %xmm2
movsd   const_half(%rip), %xmm3
mulsd   %xmm3, %xmm2
addsd   %xmm5, %xmm2                  // E^v_A in %xmm2
movsd   %xmm1, %xmm3
mulsd   CELL_A_PRIM+8(%rbp), %xmm3    // rho_A*u_A
movsd   %xmm1, W_A(%rbp)
movsd   %xmm3, W_A+8(%rbp)
movsd   %xmm2, W_A+16(%rbp)

// W_B
movsd   CELL_B_PRIM(%rbp), %xmm1      // rho_B
movsd   CELL_B_PRIM+8(%rbp), %xmm4    // u_B
movsd   CELL_B_PRIM+16(%rbp), %xmm5   // v_B
movsd   CELL_B_PRIM+24(%rbp), %xmm6   // w_B
movsd   CELL_B_PRIM+48(%rbp), %xmm7   // eps_B
mulsd   %xmm4, %xmm4
mulsd   %xmm5, %xmm5
mulsd   %xmm6, %xmm6
addsd   %xmm5, %xmm4
addsd   %xmm6, %xmm4
mulsd   %xmm1, %xmm4
movsd   const_half(%rip), %xmm5
mulsd   %xmm5, %xmm4
addsd   %xmm7, %xmm4                  // E^v_B in %xmm4
movsd   %xmm1, %xmm5
mulsd   CELL_B_PRIM+8(%rbp), %xmm5    // rho_B*u_B
movsd   %xmm1, W_B(%rbp)
movsd   %xmm5, W_B+8(%rbp)
movsd   %xmm4, W_B+16(%rbp)

// F^v = F^R + nu * (W_A - W_B)
// Load F^R
movsd   F_R(%rbp), %xmm1
movsd   F_R+8(%rbp), %xmm2
movsd   F_R+16(%rbp), %xmm3
movsd   F_R+24(%rbp), %xmm4
movsd   F_R+32(%rbp), %xmm5

// mass
movsd   W_A(%rbp), %xmm6
subsd   W_B(%rbp), %xmm6
mulsd   %xmm0, %xmm6
addsd   %xmm6, %xmm1
// x-momentum
movsd   W_A+8(%rbp), %xmm6
subsd   W_B+8(%rbp), %xmm6
mulsd   %xmm0, %xmm6
addsd   %xmm6, %xmm2
// y-momentum: no viscosity
// z-momentum: no viscosity
// energy
movsd   W_A+16(%rbp), %xmm6
subsd   W_B+16(%rbp), %xmm6
mulsd   %xmm0, %xmm6
addsd   %xmm6, %xmm5

movsd   %xmm1, F_R(%rbp)
movsd   %xmm2, F_R+8(%rbp)
movsd   %xmm3, F_R+16(%rbp)
movsd   %xmm4, F_R+24(%rbp)
movsd   %xmm5, F_R+32(%rbp)

// Store final flux to flux[5*f + v]
movq    %r10, %rax
imulq   $40, %rax            // 5 doubles * 8 = 40 bytes per face
addq    %rbx, %rax
movdqu  F_R(%rbp), %xmm0
movdqu  F_R+16(%rbp), %xmm1
movdqu  F_R+32(%rbp), %xmm2
movdqa  %xmm0, (%rax)
movdqa  %xmm1, 16(%rax)
movdqa  %xmm2, 32(%rax)

incq    %r10
jmp     .L_face_loop

.L_tiny_flux:
// F^R = 0
movdqa  const_zero(%rip), %xmm0
movdqa  %xmm0, F_R(%rbp)
movdqa  %xmm0, F_R+16(%rbp)
movdqa  %xmm0, F_R+32(%rbp)
jmp     .L_no_hybrid        // skip to artificial viscosity (which will add nu*(W_A-W_B))

.L_face_done:
// Epilogue
addq    $1536, %rsp
popq    %r15
popq    %r14
popq    %r13
popq    %r12
popq    %rbx
popq    %rbp
ret
